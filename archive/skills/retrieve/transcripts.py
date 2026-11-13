#!/usr/bin/env python3
# description: Command-line reader for Claude Code session transcripts. Searches, lists by time, and prints entries of a session and its subagents.
# source: ["../retrieve.md"]
#
# A session is <config dir>/projects/<project>/<session id>.jsonl, and its
# subagents are <session id>/subagents/agent-<agent id>.jsonl beside it, or
# <session id>/subagents/workflows/<workflow id>/agent-<agent id>.jsonl for an
# agent a workflow ran, each with a .meta.json that gives the agent's type and
# description.
#
# Each output line starts with the file's label ("main" or the agent id), the
# line number in that file, and the UTC time, so a hit can be opened with dump.
#
# Kinds of item:
#   user       the user's words, typed or queued during a turn; in a subagent
#              file, the brief and the messages from the agent that spawned it
#   assistant  the assistant's text
#   call       a tool call: the tool name, then its input
#   result     a tool result
#   other      text the harness adds: task notifications, messages from other
#              agents, skill bodies, compaction summaries

import argparse
import filecmp
import glob
import json
import os
import re
import sys

KINDS = ("user", "assistant", "call", "result", "other")
DEFAULT_KINDS = "user,assistant,call"
CHOOSE = "pass a path, or --project with the path of a project directory, to choose one"


def config_dirs():
    dirs = [os.environ.get("CLAUDE_CONFIG_DIR"), "~/.claude", "~/.claude-console"]
    seen = []
    for d in dirs:
        if d and os.path.expanduser(d) not in seen:
            seen.append(os.path.expanduser(d))
    return seen


def find_session(sid, project):
    """The transcript of a session id or, failing that, of an agent id."""
    if project:
        roots = [project] if os.path.isdir(project) else [os.path.join(d, "projects", project) for d in config_dirs()]
    else:
        roots = [p for d in config_dirs() for p in sorted(glob.glob(os.path.join(d, "projects", "*")))]
    for pattern in (sid + ".jsonl", subagent_files("*", "agent-" + sid + ".jsonl")):
        found = [p for r in roots for p in sorted(glob.glob(os.path.join(glob.escape(r), pattern), recursive=True)) if os.path.isfile(p)]
        if len(found) > 1:
            found.sort(key=os.path.getmtime, reverse=True)
            tied = [p for p in found if os.path.getmtime(p) == os.path.getmtime(found[0])]
            if len(tied) == 1:
                print(f"{sid} matches {len(found)} transcripts; reading the most recently modified, {found[0]}; {CHOOSE}:\n" + "\n".join(found[1:]), file=sys.stderr)
            elif all(filecmp.cmp(found[0], p, shallow=False) for p in tied[1:]):
                print(f"{sid} matches {len(found)} transcripts, of which the {len(tied)} most recently modified are identical copies with the same modification time; reading {found[0]}; {CHOOSE}:\n" + "\n".join(found[1:]), file=sys.stderr)
            else:
                sys.exit(f"{sid} matches more than one transcript, and the most recently modified differ in content but have the same modification time; {CHOOSE}:\n" + "\n".join(found))
        if found:
            return found[0]
    sys.exit(f"no transcript for session or agent {sid}" + (f" in project {project}" if project else ""))


def subagent_files(session, name="*.jsonl"):
    """A glob for the subagent transcripts of a session path without its .jsonl."""
    return os.path.join(session, "subagents", "**", name)


def resolve(source, project, main_only):
    """A session id, agent id or .jsonl path, as a list of (label, path)."""
    path = source if source.endswith(".jsonl") else find_session(source, project)
    if not os.path.isfile(path):
        sys.exit(f"no such file: {path}")
    if "subagents" in os.path.normpath(os.path.dirname(path)).split(os.sep):
        return [(agent_id(path), path)]
    files = [("main", path)]
    if not main_only:
        files += [(agent_id(p), p) for p in sorted(glob.glob(subagent_files(path[: -len(".jsonl")]), recursive=True))]
    return files


def agent_id(path):
    return os.path.basename(path)[: -len(".jsonl")].removeprefix("agent-")


def resolve_all(sources, project, main_only):
    out = []
    for s in sources:
        files = resolve(s, project, main_only)
        if len(sources) > 1:
            stem = os.path.basename(files[0][1]).split(".")[0][:8]
            files = [(f"{stem}:{label}", p) for label, p in files]
        out += files
    return out


def block_text(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "\n".join(b.get("text", "") if isinstance(b, dict) and b.get("type") == "text" else json.dumps(b, ensure_ascii=False) for b in content)
    return json.dumps(content, ensure_ascii=False)


def call_text(block):
    inp = block.get("input") or {}
    if block.get("name") == "Bash" and "command" in inp:
        return f"{block.get('name')} {inp['command']}"
    return f"{block.get('name')} {json.dumps(inp, ensure_ascii=False)}"


def items(entry, untagged_human):
    """The (kind, text) items of one transcript entry.

    Recent transcripts tag the user's words with origin kind "human", and text
    the harness adds as the user has another origin or none. A subagent's brief
    has none, and older transcripts tag nothing, so in those an untagged
    message counts as the user's.
    """
    etype = entry.get("type")
    meta = entry.get("isMeta") or entry.get("isCompactSummary")
    if etype == "attachment":
        a = entry.get("attachment") or {}
        if a.get("type") == "queued_command":
            human = (a.get("origin") or {}).get("kind") == "human"
            yield ("user" if human else "other"), block_text(a.get("prompt"))
        return
    if etype not in ("user", "assistant"):
        return
    content = (entry.get("message") or {}).get("content")
    if isinstance(content, str):
        origin = (entry.get("origin") or {}).get("kind")
        human = origin == "human" or (origin is None and untagged_human and not meta and not content.startswith("<"))
        yield ("user" if human else "other"), content
        return
    for b in content or []:
        t = b.get("type")
        if t == "text":
            if etype == "assistant":
                yield "assistant", b["text"]
            else:
                yield ("other" if meta else "user"), b["text"]
        elif t == "tool_use":
            yield "call", call_text(b)
        elif t == "tool_result":
            yield "result", block_text(b.get("content"))


def rows(files, kinds, tools=None, first=1, last=None):
    """Every (time, label, line, kind, text) of the files, filtered."""
    for label, path in files:
        entries = []
        with open(path) as fh:
            for ln, line in enumerate(fh, 1):
                try:
                    entries.append((ln, json.loads(line)))
                except json.JSONDecodeError:
                    continue
        untagged_human = label.split(":")[-1] != "main" or not any("origin" in e for _, e in entries)
        for ln, entry in entries:
            if ln < first or (last is not None and ln > last):
                continue
            ts = (entry.get("timestamp") or "")[:19]
            for kind, text in items(entry, untagged_human):
                if kind not in kinds:
                    continue
                if tools and not (kind == "call" and text.split(" ", 1)[0] in tools):
                    continue
                yield ts, label, ln, kind, text


def one_line(text):
    return text.replace("\r", "").replace("\n", "\\n")


def clip(text, width):
    return text if len(text) <= width else text[:width] + f"…(+{len(text) - width})"


def parse_kinds(args):
    kinds = set(args.kinds.split(","))
    bad = kinds - set(KINDS)
    if bad:
        sys.exit(f"unknown kinds: {', '.join(sorted(bad))}; kinds are {', '.join(KINDS)}")
    tool = getattr(args, "tool", None)
    tools = set(tool.split(",")) if tool else None
    if tools:
        kinds = {"call"}
    return kinds, tools


def cmd_grep(args):
    pat = re.compile(args.pattern, re.I if args.ignore_case else 0)
    kinds, tools = parse_kinds(args)
    half = args.width // 2
    for ts, label, ln, kind, text in rows(resolve_all(args.sources, args.project, args.main_only), kinds, tools):
        m = pat.search(text)
        if not m:
            continue
        lo, hi = max(0, m.start() - half), m.end() + half
        excerpt = ("…" if lo else "") + text[lo:hi] + ("…" if hi < len(text) else "")
        print(f"{label} L{ln} {ts} {kind}: {one_line(excerpt)}")


def cmd_window(args):
    kinds, tools = parse_kinds(args)
    files = resolve_all(args.sources, args.project, args.main_only)
    found = [r for r in rows(files, kinds, tools) if args.start <= r[0] <= args.end]
    for ts, label, ln, kind, text in sorted(found):
        print(f"{ts} {label} L{ln} {kind}: {clip(one_line(text), args.width)}")


def cmd_dump(args):
    files = resolve(args.source, args.project, args.agent is None)
    if args.agent:
        files = [f for f in files if f[0].startswith(args.agent) and f[0] != "main"]
        if len(files) != 1:
            sys.exit(f"agent id {args.agent} matches {len(files)} subagent files")
    label, path = files[0]
    if args.start is None:
        first, end = 1, None
    elif args.start < 1:
        sys.exit("line numbers count from 1")
    else:
        first, end = args.start, args.end if args.end is not None else args.start
    kinds, _ = parse_kinds(args)
    for ts, label, ln, kind, text in rows(files[:1], kinds, first=first, last=end):
        print(f"{label} L{ln} {ts} {kind}: {clip(text, args.width)}\n")



def cmd_agents(args):
    for label, path in resolve(args.source, args.project, False)[1:]:
        try:
            with open(path[: -len(".jsonl")] + ".meta.json") as fh:
                meta = json.load(fh)
        except (OSError, json.JSONDecodeError):
            meta = {}
        times = [ts for ts, *_ in rows([(label, path)], set(KINDS), None) if ts]
        span = f"{times[0]} {times[-1]}" if times else "- -"
        print(f"{label} {span} {meta.get('agentType', '?')}: {meta.get('description', '')}")


def main():
    p = argparse.ArgumentParser(
        description="Read Claude Code session transcripts. A SESSION is a session id, an agent id, or a path to a .jsonl transcript; "
        "an agent id stands for that subagent's transcript, and an id is looked up under the projects directory of $CLAUDE_CONFIG_DIR, ~/.claude and ~/.claude-console. "
        f"Where an id matches more than one transcript, the most recently modified is read, or one of them where the most recently modified are identical copies with the same modification time, and the others are printed on stderr; {CHOOSE}. "
        "A session file brings its subagent transcripts with it; a subagent file stands alone. Times are UTC, as YYYY-MM-DDTHH:MM:SS or any prefix of it.",
    )
    sub = p.add_subparsers(dest="cmd", required=True)

    def common(sp, kinds, width):
        sp.add_argument("--project", help="project directory, as its name under projects/ or a path (write --project=NAME when NAME starts with -); narrows the lookup of a session id")
        sp.add_argument("--kinds", default=kinds, help=f"comma-separated kinds to show, of {', '.join(KINDS)} (default {kinds})")
        sp.add_argument("-w", "--width", type=int, default=width, help=f"characters of text to print per item (default {width})")

    g = sub.add_parser("grep", help="regex search over the items of sessions and files")
    g.add_argument("pattern")
    g.add_argument("sources", nargs="+", metavar="SESSION")
    g.add_argument("-i", "--ignore-case", action="store_true")
    g.add_argument("--tool", help="comma-separated tool names; search only calls of these tools")
    g.add_argument("--main-only", action="store_true", help="leave out subagent transcripts")
    common(g, DEFAULT_KINDS, 300)
    g.set_defaults(func=cmd_grep)

    w = sub.add_parser("window", help="the items between two times, in time order across files")
    w.add_argument("start")
    w.add_argument("end", help="inclusive; a prefix such as 2026-10-02T14:30 covers that whole minute")
    w.add_argument("sources", nargs="+", metavar="SESSION")
    w.add_argument("--tool", help="comma-separated tool names; show only calls of these tools")
    w.add_argument("--main-only", action="store_true", help="leave out subagent transcripts")
    common(w, DEFAULT_KINDS, 300)
    w.set_defaults(func=cmd_window)

    d = sub.add_parser("dump", help="the items on a range of lines of one transcript file, or all of it with no START (line numbers, not times)")
    d.add_argument("source", metavar="SESSION")
    d.add_argument("start", type=int, nargs="?", help="first line number, counted from 1: the L<n> label that the other subcommands print. Not a time. Optional: without it, the whole file prints.")
    d.add_argument("end", type=int, nargs="?", help="last line number, inclusive (default START, so START alone prints the one item on that line; needs START). Not a time.")
    d.add_argument("--agent", help="a subagent's id, or a prefix of it; dump that subagent's file instead of the main one")
    common(d, ",".join(KINDS), 1500)
    d.set_defaults(func=cmd_dump)

    a = sub.add_parser("agents", help="a session's subagents: id, first and last time, type, and description")
    a.add_argument("source", metavar="SESSION")
    a.add_argument("--project", help="project directory, as its name under projects/ or a path")
    a.set_defaults(func=cmd_agents)

    # The top-level usage gives each subcommand's usage line, so its arguments and their order show without the subcommand's --help.
    p.usage = "\n       ".join(sp.format_usage().removeprefix("usage: ").rstrip() for sp in (g, w, d, a))

    args = p.parse_args()
    if args.cmd == "window":
        args.end += "￿"
    args.func(args)


if __name__ == "__main__":
    try:
        main()
        sys.stdout.flush()
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
