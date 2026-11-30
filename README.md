# rex-goto

[![CI](https://github.com/sfrieds3/rex-goto/actions/workflows/ci.yml/badge.svg)](https://github.com/sfrieds3/rex-goto/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/sfrieds3/rex-goto?sort=semver)](https://github.com/sfrieds3/rex-goto/releases)

Fuzzy-search every pane in [Rex](https://www.superlogical.com/rex) at once. rex-goto gathers the scrollback of each terminal pane in every session, plus the transcript of each Pi, Claude Code or Codex agent running in one, and lists the lines in [fzf](https://github.com/junegunn/fzf). The preview shows the match in its buffer, centred and scrollable. Open the whole buffer at that line, or go to the pane it came from.

```text
┌──────────────────────────────────────────────────────────────────────┐
│ all/all> trace                                                       │
│   3/5120 ─────────────────────────────────────────────────────────── │
│ ▌ ops:2 scroll    Traceback (most recent call last):                 │
│   dev:1 claude    ▌ tool: Bash                                       │
│ ╭──────────────────────────────────────────────────────────────────╮ │
│ │ ops · window 2 logs · scrollback · block:…                 41/90 │ │
│ │ 40 $ ./run-job                                                   │ │
│ │ 41 Traceback (most recent call last):                            │ │
│ │ 42   File "job.py", line 12, in <module>                         │ │
│ ╰──────────────────────────────────────────────────────────────────╯ │
└──────────────────────────────────────────────────────────────────────┘
```

## Features

- Searches every placed terminal pane in every Rex session. Floating layers, this picker's among them, are left out. With `hosts`, it also searches the panes on your other Rex servers.
- Agent panes also get their transcript: user and assistant turns, tool calls and tool results (each result clipped to 200 lines), so you can find what scrolled away or never showed on screen.
- Rows start with the pane the picker opened from, then its window, its session, and the rest; within a pane, the newest line comes first. fzf matches only the line's text until Alt-L adds the `session:window source` label, so `ops:2 trace` finds a traceback in tab 2 of `ops`.
- The preview shows the whole buffer with line numbers and the match in reverse video, centred. Shift-Up/Down scroll it.
- Ctrl-R narrows the scope to this host, this session or this window (host only shows up when you search other hosts); Ctrl-S narrows the source to scrollback, agent transcripts, or just what you asked, what the agent replied, or its tool calls and results. The list reloads in place.
- A line repeated in a pane, like a prompt or a progress line, shows once, at its newest copy. The preview and the editor still show every copy.
- Tab selects lines, and Ctrl-Y copies every selected line, in the order you picked them.
- Alt-T lists every session and tab; pick one to search only it, or `all` to search everything again. The prompt shows what you picked.
- Alt-R collects every pane again without closing the picker, for output that arrived since it opened. The list keeps its rows until the new ones are in.

## Requirements

- Rex with Lua configuration (`~/.config/rex/init.lua`)
- Python 3.10 or newer (standard library only)
- [fzf](https://github.com/junegunn/fzf) 0.63 or newer (for `change-nth`, `print` and the footer) and `rex` on the pane's `PATH` (Rex adds `rex` to the panes it starts)

## Install

Clone the repository, or download a [release](https://github.com/sfrieds3/rex-goto/releases):

```sh
git clone https://github.com/sfrieds3/rex-goto ~/code/rex-goto
```

Load it from `~/.config/rex/init.lua` and bind the `rex_goto` action:

```lua
local root = os.getenv("HOME") .. "/code/rex-goto"
package.path = root .. "/lua/?.lua;" .. package.path
require("rex_goto").setup({ root = root })

rex.bind("cmd+shift+f", "rex_goto")
```

Then run `rex config reload`. The action also shows up in the command palette as "Search All Panes and Agent Transcripts". It opens fzf in a floating layer over the current tab; when you finish, the layer closes.

### Remote sessions

The action works in a remote session too, where the pane runs on another machine. The module reads `rex_goto.py` from `root` on the machine running your config, and passes the text in the pane's command; a small launcher saves it under `~/.cache/rex-goto` (or `$XDG_CACHE_HOME/rex-goto`) on the pane's machine, one directory per version, and runs it from there. Nothing needs to be installed at the same path there, but that machine needs Python 3.10 or newer and fzf, with `rex` on the pane's `PATH`.

## Usage

| Key | Action |
| --- | --- |
| Enter | open the buffer at the matching line in `editor` (`nvim -R`), inside the layer |
| Alt-Enter, Ctrl-O | go to the pane: show its session and window, and focus it |
| Tab, Shift-Tab | select or unselect the line |
| Ctrl-Y | copy the selected lines, or the line under the cursor |
| Ctrl-R | next scope: all, host, session, window |
| Ctrl-S | next source: all, scroll, agent, user, assistant, tool |
| Alt-L | search labels too, or only the text again |
| Alt-T | pick a session or tab to search, or leave the list |
| Alt-R | collect every pane again |
| Shift-Up/Down | scroll the preview |
| Ctrl-/ | toggle the preview |
| Esc | leave the session and tab list, or cancel |
| Ctrl-C | cancel |

fzf's search syntax works as usual: start a term with `'` for an exact match, or `^`/`$` to anchor it. Enter, Alt-Enter and Ctrl-O act on the line under the cursor even when others are selected.

### Which transcript belongs to a pane

rex-goto finds the outermost agent in each pane's process chain, the same way Agentmux does, then picks its transcript:

1. If the agent's command line names a conversation (`claude --resume ID`, `claude --session-id ID`, `codex resume ID`, `pi --session FILE`), that one.
2. Otherwise, a transcript started in the agent's working directory and written since the agent started. When several agents share a directory, the most recently started one takes the most recently written transcript.

Transcripts are read from `~/.pi/agent/sessions`, `~/.claude/projects` and `~/.codex/sessions`; `PI_AGENT_DIR` (or `PI_CODING_AGENT_DIR`), `CLAUDE_CONFIG_DIR` and `CODEX_HOME` move them. Subagent transcripts and `codex exec` runs are skipped.

### Other hosts

Rex hosts are the other Rex servers you connect to by label (`rex hosts`). With `hosts = "all"` or a list of labels, rex-goto asks each one for its panes at the same time as the local server. A host that doesn't answer within the timeout is left out. Their labels start with the host, as in `studio/dev:1 scroll`, and they come after every local pane.

A pane on another host is only searched for its scrollback: its agent and transcripts are on that machine. Going to such a pane focuses it on its own server, since your app shows the local server's sessions.

To search just one session or tab, pin it with `sessions` or `windows`, or bind a second action:

```lua
require("rex_goto").setup({ root = root, action = "rex_goto_ops", sessions = { "ops" } })
```

## Configuration

Pass options to `setup`:

```lua
require("rex_goto").setup({
  root = root,
  scope = "session",
  max_lines = 5000,
  preview_window = "right,55%",
  editor = "less -R",
})
```

| Option | Default | Notes |
| --- | --- | --- |
| `root` | | Checkout directory, on the machine running your config. Required: Rex doesn't give modules their file name. |
| `action` | `rex_goto` | Name of the action to define. Call `setup` twice for two variants. |
| `python` | `python3` | Interpreter for `rex_goto.py`. |
| `bounds` | `{ 0.05, 0.05, 0.9, 0.9 }` | Layer position and size as fractions of the window: x, y, width, height. |
| `scope` | `all` | Starting scope: `all`, `host`, `session` or `window`. |
| `hosts` | `local` | Rex servers to search: `local`, `all` (this one and every host in `rex hosts`), or host labels, as a list or comma-separated. |
| `sessions` | | Only search these sessions, by label or ID, e.g. `{ "ops" }`. |
| `windows` | | Only search these windows (tabs), by position or label, e.g. `{ 1, "logs" }`. |
| `source` | `all` | Starting source: `all`, `scroll`, `agent`, or a transcript role: `user`, `assistant` or `tool`. |
| `max_lines` | `20000` | Newest lines kept per buffer. |
| `transcripts` | `true` | Search agent transcripts. `false` searches scrollback only. |
| `dedupe` | `true` | Show a line repeated in a buffer once, at its newest copy. `false` shows every copy. |
| `editor` | `nvim -R` | Command Enter runs as `editor +LINE FILE`. `$REX_GOTO_EDITOR` changes the default. |
| `clip_tool` | | Copy command. Without it, `pbcopy`, then `wl-copy` (with `WAYLAND_DISPLAY`) or `xclip` (with `DISPLAY`), else OSC 52. |
| `fzf_tool` | `fzf` | fzf command. |
| `fzf_layout` | `reverse` | fzf `--layout`. |
| `fzf_unset_default_opts` | `true` | Ignore `FZF_DEFAULT_OPTS` and `FZF_DEFAULT_OPTS_FILE`. |
| `preview_window` | `down,60%` | Position and size part of fzf's `--preview-window`; rex-goto adds the header line and the centring. |

## Development

```sh
python3 -m unittest discover -s tests -v
lua tests/test_lua.lua
ruff check . && ruff format --check .
```

## License

MIT
