#!/usr/bin/python3
"""PreToolUse hook on Bash and Monitor: puts `run_heavy.py` before each heavy
command of a call that runs outside it, and denies the call where it cannot, or
where a command inside it has a worker-count argument over its `--cpus`. The hook
checks only a call whose working directory is in a project with a
`.claude/heavy.json` (`heavy_project.py`).

A rewritten call goes through the session's permission checks as rewritten, since the
hook gives no permission decision for it. The gate it adds declares the worker
count of the command, or `REWRITE_CPUS`. The rewrite is used only where the check
of the new command finds nothing to refuse and its words differ from the
old ones by the gates alone (`rewritten`).

The check reads each simple command of the call, and of the `-c` script of a
`bash`, `sh` or `zsh` it runs, past environment assignments, wrappers such as
`timeout` and `uv run`, and an interpreter given a script or module. A command
is heavy where its program and subcommand stand in the project's `heavy`, or
where it gives `--workers`, `--jobs` or `--threads` over 1, or `cargo` gives
`-j` over 1. A command with `--help` or `--version` is not heavy. A heavy
command is gated where `run_heavy.py` is among its wrappers or among the
wrappers of the shell command that holds it, and the gate declares the
`--cpus` that follows it (1 where none does), at most the `--cpus` of the
gates around it.

A worker count that the command line does not give as a number, such as a
shell variable, is not read.

A command is also heavy where the Python code its interpreter runs calls a
module of `heavy` whose entry is `null`. That code is the `-c` argument of a
`python`, the text of the `.py` script file a `python` runs, or the bodies of
the heredocs of the call where a `python` runs neither `-c` code nor a
script. A call counts where its function is a name, or a chain of attribute
names, that starts at a name an `import` or a `from ... import` binds to the
module or to a name of it, or where the code gives `from <module> import *`.
Code that does not parse, and a script file that cannot be read as text,
call nothing.

The hook fails open: where the check raises, it denies nothing and prints
the error on stderr.

Standard library only, Python 3.9."""

from __future__ import annotations

import ast
import json
import os
import re
import shlex
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, FrozenSet, Iterator, List, Optional, Tuple

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import heavy_project  # noqa: E402

Heavy = Dict[str, Optional[FrozenSet[str]]]

GATE = "run_heavy.py"
FORM = "$HOME/.claude/heavy/run_heavy.py [--cpus <n>] [--need now|soon|idle] <command>"
SHELLS = frozenset({"bash", "sh", "zsh"})
WORKER_OPTIONS = frozenset({"--workers", "--jobs", "--threads"})
NOT_RUNS = frozenset({"--help", "--version"})
GATE_OPTIONS = frozenset({"--cpus", "--need"})
GATE_PATH = "$HOME/.claude/heavy/run_heavy.py"
REWRITE_CPUS = 4
"""The `--cpus` of a gate the hook adds to a command that gives no worker count."""

# Shell words.

OPERATORS = "();<>|&\n"
"""The characters of the shell's control and redirection operators."""

HEREDOC = re.compile(r"<<-?\s*(['\"]?)([^\s<>|&;()'\"]+)\1([^\n]*)\n.*?\n\s*\2[ \t]*(?=\n|$)", re.S)
"""A heredoc: its `<<WORD` or `<<-WORD` redirection, the rest of its line, its body and the line
that ends it."""

QUOTED_OR_ESCAPED = re.compile(r"'[^']*'|\"(?:[^\"\\]|\\.)*\"|\\.", re.S)

OPERATOR = re.compile(r"&&|\|\||\|&|;;&?|;&|&>>|&>|>>|>&|<&|<<<|<>|>\||[();|&<>\n]")
"""One control or redirection operator, longest form first, out of a run of `OPERATORS` characters."""

MASKED = {c: chr(0xE000 + i) for i, c in enumerate(OPERATORS)}
"""The private-use character that stands for each operator character inside quotes or after a
backslash while the lexer reads, so a quoted operator character is part of a word."""

UNMASKED = str.maketrans({m: c for c, m in MASKED.items()})


COMMENT = re.compile(QUOTED_OR_ESCAPED.pattern + r"|(?<![^\s;&|()])#[^\n]*", re.S)
"""What `QUOTED_OR_ESCAPED` matches, or a comment, which ends before its newline."""


def joined(command: str) -> str:
    """`command` without its comments, and with each backslash before a newline outside quotes cut
    with that newline."""
    return COMMENT.sub(lambda m: "" if m[0] == "\\\n" or m[0][0] == "#" else m[0], command)


def without_heredocs(command: str) -> str:
    """`command` with each heredoc's redirection, body and ending line in place of a space."""
    return HEREDOC.sub(lambda m: " " + m[3], command)


def masked(command: str) -> str:
    return QUOTED_OR_ESCAPED.sub(lambda m: m[0].translate(str.maketrans(MASKED)), command)


def segments(command: str) -> List[List[str]]:
    """The words of each simple command of `command`, without its redirections and heredocs, or
    none where the quoting is unbalanced."""
    lexer = shlex.shlex(masked(joined(without_heredocs(command))), posix=True, punctuation_chars=OPERATORS)
    lexer.whitespace = " \t\r"
    lexer.whitespace_split = True
    lexer.commenters = ""
    out: List[List[str]] = []
    words: List[str] = []
    redirect = False
    try:
        for token in lexer:
            if token and set(token) <= set(OPERATORS):
                for operator in OPERATOR.findall(token):
                    if redirect:
                        continue
                    if set(operator) & set("<>"):
                        if words and words[-1].isdigit():
                            words.pop()
                        redirect = True
                    else:
                        out.append(words)
                        words = []
            elif redirect:
                redirect = False
            else:
                words.append(token.translate(UNMASKED))
    except ValueError:
        return []
    out.append(words)
    return [w for w in out if w]


OPENERS = {"do", "then", "else", "elif", "if", "while", "until", "!", "{"}
ASSIGNMENT = re.compile(r"^(\w+)=(.*)$", re.S)
VARIABLE = re.compile(r"\$\{(\w+)\}|\$(\w+)")


def simple_commands(command: str) -> Iterator[Tuple[int, List[str]]]:
    """The index in `segments` and the words of each simple command of `command`, past the keywords that open it, with the
    values of the shell variables set before it put in place of their names."""
    values: Dict[str, str] = {}

    def expand(word: str) -> str:
        return VARIABLE.sub(lambda m: values.get(m.group(1) or m.group(2), m.group(0)), word)

    for n, words in enumerate(segments(command)):
        while words and words[0] in OPENERS:
            words.pop(0)
        if words and words[0] == "export":
            words.pop(0)
        sets = [ASSIGNMENT.match(w) for w in words]
        if words and all(sets):
            for m in sets:
                if m:
                    values[m.group(1)] = expand(m.group(2))
            continue
        yield n, [expand(w) for w in words]


WRAPPERS = {"timeout", "time", "nice", "env", "exec", "command", "sudo", "uv", "run", GATE}
UV_OPTIONS = frozenset({"--env-file", "--with", "--python", "-p", "--project", "--directory", "--package",
                        "--extra", "--group", "--from"})
WRAPPER_OPTIONS = {"timeout": frozenset({"-s", "-k"}),
                   "time": frozenset({"-o"}),
                   "nice": frozenset({"-n"}),
                   "env": frozenset({"-u", "--unset", "-C", "--chdir", "-S", "--split-string"}),
                   "uv": UV_OPTIONS, "run": UV_OPTIONS,
                   GATE: GATE_OPTIONS}
"""The options of each wrapper that take the next word as their value."""


def segment_program(words: List[str]) -> Tuple[Optional[str], List[str]]:
    """The program a simple command runs, and its arguments, past environment assignments,
    wrappers, and an interpreter given a script or module."""
    i, interp, wrapper = 0, None, None
    while i < len(words):
        t = words[i]
        base = Path(t).name
        if interp is None and base in WRAPPERS:
            wrapper, i = base, i + 1
        elif interp is None and (ASSIGNMENT.match(t) or re.fullmatch(r"\d+[smh]?", t)):
            i += 1
        elif interp is None and re.fullmatch(r"python[\d.]*|bash|sh|zsh", base):
            interp, i = base, i + 1
        elif interp and t == "-c":
            return interp, words[i + 1:]
        elif interp and t == "-m" and i + 1 < len(words):
            return words[i + 1], words[i + 2:]
        elif interp and t.startswith("-") and t != "-":
            i += 1
        elif interp and t != "-" and not t.startswith("<"):
            return base, words[i + 1:]
        elif interp:
            return interp, words[i + 1:]
        elif wrapper and t in WRAPPER_OPTIONS.get(wrapper, frozenset()):
            i += 2
        elif t.startswith("-"):
            i += 1
        else:
            return base, words[i + 1:]
    return interp, []


# The check.


@dataclass(frozen=True)
class Gate:
    """A gate call around a command: the CPUs it declares, or None where its `--cpus` is not a number."""

    cpus: Optional[int]


def narrowed(outer: Optional[Gate], inner: Optional[Gate]) -> Optional[Gate]:
    """The gate a command runs under where `inner` runs under `outer`."""
    if outer is None or inner is None:
        return inner or outer
    known = [n for n in (outer.cpus, inner.cpus) if n is not None]
    return Gate(min(known) if known else None)


def gate_of(prefix: List[str]) -> Optional[Gate]:
    """The gate among the wrappers `prefix`, the words before a program."""
    for at, word in enumerate(prefix):
        if Path(word).name != GATE:
            continue
        cpus: Optional[int] = 1
        rest = prefix[at + 1:]
        while rest and rest[0].partition("=")[0] in GATE_OPTIONS:
            name, equals, value = rest.pop(0).partition("=")
            if not equals and rest:
                value = rest.pop(0)
            if name == "--cpus":
                cpus = int(value) if value.isdigit() else None
        return Gate(cpus)
    return None


def workers(program: str, args: List[str]) -> Optional[int]:
    """The largest worker count that the arguments `args` of `program` give, or None."""
    found: List[int] = []
    for at, arg in enumerate(args):
        name, equals, value = arg.partition("=")
        if name in WORKER_OPTIONS or (program == "cargo" and name == "-j"):
            if not equals:
                value = args[at + 1] if at + 1 < len(args) else ""
        elif program == "cargo" and arg.startswith("-j"):
            value = arg[2:]
        else:
            continue
        if value.isdigit():
            found.append(int(value))
    return max(found, default=None)


def subcommand(args: List[str]) -> Optional[str]:
    """The first argument that is no option and no toolchain."""
    return next((a for a in args if not a.startswith(("-", "+"))), None)


def heavy(program: str, args: List[str], programs: Heavy) -> bool:
    if NOT_RUNS & set(args):
        return False
    if program in programs:
        subcommands = programs[program]
        if subcommands is None or subcommand(args) in subcommands:
            return True
    return (workers(program, args) or 0) > 1


def bindings(tree: ast.AST) -> Tuple[Dict[str, str], List[str]]:
    """The dotted name each name that an import of `tree` binds stands for, and the modules it
    gives `from <module> import *`."""
    names: Dict[str, str] = {}
    stars: List[str] = []
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            for alias in node.names:
                if alias.asname:
                    names[alias.asname] = alias.name
                else:
                    first = alias.name.partition(".")[0]
                    names[first] = first
        elif isinstance(node, ast.ImportFrom) and node.module and not node.level:
            for alias in node.names:
                if alias.name == "*":
                    stars.append(node.module)
                else:
                    names[alias.asname or alias.name] = f"{node.module}.{alias.name}"
    return names, stars


def dotted(function: ast.expr) -> Optional[List[str]]:
    """The names of the chain `a.b.c` that `function` is, or None."""
    if isinstance(function, ast.Name):
        return [function.id]
    if isinstance(function, ast.Attribute):
        head = dotted(function.value)
        if head is not None:
            return [*head, function.attr]
    return None


def heavy_calls(code: str, programs: Heavy) -> Optional[str]:
    """The first module of `programs` with entry None whose callable the Python `code` calls, or None."""
    try:
        tree = ast.parse(code)
    except (SyntaxError, ValueError):
        return None
    names, stars = bindings(tree)
    called: List[str] = []
    for node in ast.walk(tree):
        if isinstance(node, ast.Call):
            chain = dotted(node.func)
            if chain is not None and chain[0] in names:
                called.append(".".join([names[chain[0]], *chain[1:]]))
    return next((module for module, subcommands in programs.items()
                 if subcommands is None
                 and (module in stars or any(name.startswith(module + ".") for name in called))), None)


def script_text(path: Path) -> Optional[str]:
    try:
        return path.read_text()
    except (OSError, UnicodeDecodeError):
        return None


def heredoc_bodies(command: str) -> str:
    return "\n".join(m[0].partition("\n")[2].rpartition("\n")[0] for m in HEREDOC.finditer(command))


def python_code(program: str, args: List[str], prefix: List[str], command: str, cwd: Path) -> Optional[str]:
    """The Python code that the simple command `program` with `args`, after the words `prefix`, runs."""
    if re.fullmatch(r"python[\d.]*", program):
        if prefix[-1:] == ["-c"]:
            return args[0] if args else None
        return heredoc_bodies(command)
    if program.endswith(".py"):
        return script_text(cwd / prefix[-1])
    return None


def refusal(program: str, args: List[str], prefix: List[str], gate: Optional[Gate],
            command: str, cwd: Path, programs: Heavy) -> Optional[str]:
    """The reason to refuse the command `program` with `args`, which runs under `gate`, or None."""
    module = None
    if not heavy(program, args, programs):
        code = python_code(program, args, prefix, command, cwd) if programs else None
        module = heavy_calls(code, programs) if code else None
        if module is None:
            return None
    if gate is None:
        what = (f"`{program}` runs code that calls `{module}`, a heavy module, outside the gate."
                if module else f"`{program}` is a heavy command and runs outside the gate.")
        return f"Blocked: {what} Run it as `{FORM}`, with `--cpus` the processes or threads it runs at once."
    count = workers(program, args)
    if count is not None and gate.cpus is not None and count > gate.cpus:
        return (f"Blocked: `{program}` runs {count} workers, over the {gate.cpus} CPUs its gate call declares. "
                f"Run it as `$HOME/.claude/heavy/run_heavy.py --cpus {count} <command>`.")
    return None


def refusals(command: str, outer: Optional[Gate], cwd: Path, programs: Heavy) -> Iterator[str]:
    """The reason to refuse each heavy command of `command`, which runs in `cwd` under `outer`."""
    for _, reason in indexed_refusals(command, outer, cwd, programs):
        yield reason


def indexed_refusals(command: str, outer: Optional[Gate], cwd: Path,
                     programs: Heavy) -> Iterator[Tuple[int, str]]:
    """Each reason of `refusals`, with the index in `segments` of the simple command it is for."""
    for n, words in simple_commands(command):
        program, args = segment_program(words)
        if program is None:
            continue
        prefix = words[:len(words) - len(args)]
        gate = narrowed(outer, gate_of(prefix))
        if program in SHELLS and prefix[-1:] == ["-c"] and args:
            for reason in refusals(args[0], gate, cwd, programs):
                yield n, reason
        else:
            reason = refusal(program, args, prefix, gate, command, cwd, programs)
            if reason is not None:
                yield n, reason


# The rewrite.

SHELL_WORDS = frozenset({"time", "exec", "command"})
"""The wrappers that the shell itself runs, which a gate goes after."""


def gate_index(words: List[str]) -> Optional[int]:
    """The index in the simple command `words` that a gate goes at: past the keywords, assignments
    and `SHELL_WORDS` that open it. None where `sudo` runs the command, which a gate cannot track."""
    at = 0
    while at < len(words) and (words[at] in OPENERS or words[at] in SHELL_WORDS or words[at] == "export"
                               or ASSIGNMENT.match(words[at])):
        at += 1
    if at == len(words) or words[at].startswith("-") or any(Path(w).name == "sudo" for w in words[at:]):
        return None
    return at


def gated_at(command: str, n: int, cpus: int) -> Optional[str]:
    """`command` with a gate of `cpus` before simple command `n`, or None where no place in the text
    changes the words of the command by that gate alone."""
    before = segments(command)
    at = gate_index(before[n])
    if at is None:
        return None
    gate = [GATE_PATH, "--cpus", str(cpus)]
    wanted = [*before[:n], [*before[n][:at], *gate, *before[n][at:]], *before[n + 1:]]
    for place in re.finditer(r"(?<![^\s;&|()`])(?=[^\s;&|()<>])", command):
        new = command[:place.start()] + " ".join(gate) + " " + command[place.start():]
        if segments(new) == wanted:
            return new
    return None


def rewritten(command: str, cwd: Path, programs: Heavy) -> Optional[str]:
    """`command` with a gate before each heavy command that runs outside one, or None where the
    result would still be refused."""
    n = 0
    while n < len(segments(command)):
        words = segments(command)[n]
        if any(at == n for at, _ in indexed_refusals(command, None, cwd, programs)):
            if gate_of(words) is not None:
                return None
            new = gated_at(command, n, min(workers(*segment_program(words)) or REWRITE_CPUS, os.cpu_count() or 1))
            if new is None:
                return None
            command = new
        n += 1
    return None if any(refusals(command, None, cwd, programs)) else command


def answer(hook: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    """The hook's output for the Bash or Monitor call of `hook`, or None where the call stands."""
    if hook.get("tool_name") not in ("Bash", "Monitor"):
        return None
    command = (hook.get("tool_input") or {}).get("command")
    if not command:
        return None
    cwd = Path(hook.get("cwd") or os.getcwd())
    if heavy_project.config_path(str(cwd)) is None:
        return None
    programs = heavy_project.heavy_programs(heavy_project.settings(str(cwd)))
    reasons = list(refusals(command, None, cwd, programs))
    if not reasons:
        return None
    new = rewritten(command, cwd, programs)
    if new is None:
        return {"permissionDecision": "deny", "permissionDecisionReason": "\n".join(reasons)}
    return {"updatedInput": {**hook["tool_input"], "command": new},
            "additionalContext": f"The command was changed to `{new}`, since it holds a heavy command. "
                                 f"To choose the CPUs or the need, write the gate yourself: `{FORM}`."}


def main() -> int:
    try:
        output = answer(json.loads(sys.stdin.read()))
    except Exception as error:
        print(f"heavy_command_hook.py: allowed: the check failed: {type(error).__name__}: {error}", file=sys.stderr)
        return 0
    if output is not None:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", **output}}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
