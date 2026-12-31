---
name: scp
description: >-
  Prints ready-to-run scp commands for downloading task files from the
  current SSH server, including files with identical names. Use for /scp
  with a file, artifact or task reference.
---

# SCP Download Command

Resolve the requested files from the conversation and the files actually
used for the task. Verify each is a regular file on the current remote
server and obtain its absolute path. Use the SSH username, reachable host
or alias and port from the user or current connection. Ask if the file
selection or reachable endpoint is unclear.

- Return only one `bash` code block for the user to run locally. Never run
  `scp` or change remote files to prepare the download.
- Start every line with `scp`. Add `-P <port>` only for a known non-default
  port that the alias does not cover. Shell-quote the whole remote operand
  `user@host:/absolute/path` and the explicit local destination.
- Emit one command per file. Join commands with `&& \` followed by a newline.
  Use unique local filenames. For identical basenames, derive concise names
  from distinguishing source directories. Ask if no safe choice is clear.
- Omit setup commands, placeholders, variables, `~`, globs and command
  substitutions.
