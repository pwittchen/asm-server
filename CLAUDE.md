# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

- `make` — assemble and link `server.s` into `./server` via `clang -arch arm64`.
- `make run` — build (if needed) and start the server in the foreground on `0.0.0.0:8080`. Logs each request and response to stderr framed by `>>> REQUEST >>>` / `<<< RESPONSE <<<` / `--- END ---`.
- `make test` — `curl -i` a sample request against a separately running server. Override target with `make test HOST=… PORT=…` (defaults: `127.0.0.1:8080`).
- `make clean` — remove the binary.

There is no test suite; verification is manual via `make test` (or any `curl`) against a running `./server`.

## Architecture

Single-file ARM64 assembly program (`server.s`) targeting macOS (Darwin) on Apple Silicon. No libc — all I/O goes through raw BSD syscalls invoked with `svc #0x80` (syscall number in `x16`, args in `x0`–`x5`, return in `x0`). The entry point `_main` is the conventional symbol clang's driver expects when linking a Mach-O executable, which is why building reduces to a single `clang -arch arm64` invocation.

Control flow is one synchronous accept loop: `socket` → `setsockopt(SO_REUSEADDR)` → `bind` → `listen`, then forever `accept` → `read` → log → `write` (response) → `close`. There is no concurrency, no HTTP parsing, and no keep-alive — every connection gets the same fixed `Hello, World!` response and is closed.

Register conventions used across the loop:
- `x19` — listen fd (callee-saved, lives for the program's lifetime).
- `x20` — current client fd.
- `x21` — bytes read from the client (used to bound the request log write).

Data layout in `__DATA`:
- `sockaddr` — pre-built `struct sockaddr_in` for `0.0.0.0:8080`. Port is hardcoded big-endian (`0x1f, 0x90`); changing the port means editing those two bytes.
- `response`, `log_req`, `log_res`, `log_end` — fixed byte blobs, each followed by an `_end` label and an `.equ ..._len, end - start` so the assembler computes lengths at build time. `Content-Length` in `response` is hardcoded and must be kept in sync with the body length if the body is edited.
- `request_buf` (in `__DATA,__bss`) — 4 KB scratch buffer for the single `read()` per connection. A real HTTP server would loop on read; here one read is enough to log what curl sends.

Syscall and socket constants are defined as `.equ` at the top of the text section — add new ones there rather than inlining magic numbers.
