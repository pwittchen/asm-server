# asm-server

A minimal HTTP/1.1 server written in ARM64 assembly for macOS (Apple Silicon). No libc, no dependencies — every socket call goes straight to a Darwin BSD syscall via `svc #0x80`.

It listens on `0.0.0.0:8080`, replies `Hello, World!` to every connection, and mirrors the request and response to stderr.

## Requirements

- macOS on Apple Silicon (arm64)
- Xcode Command Line Tools (`clang`, `as`, `ld`)

## Build & run

```sh
make          # assemble and link → ./server
make run      # start the server on :8080 (foreground, Ctrl-C to stop)
make test     # curl a sample request against a running server
make clean    # remove the binary
```

`make test` accepts overrides:

```sh
make test HOST=127.0.0.1 PORT=8080
```

## Example

Terminal 1:

```sh
$ make run
./server
```

Terminal 2:

```sh
$ make test
HTTP/1.1 200 OK
Content-Type: text/plain; charset=utf-8
Content-Length: 14
Connection: close

Hello, World!
```

Terminal 1 (server log):

```
>>> REQUEST >>>
GET /hello?name=world HTTP/1.1
Host: 127.0.0.1:8080
User-Agent: curl/8.7.1
Accept: */*
X-Demo: 1


<<< RESPONSE <<<
HTTP/1.1 200 OK
Content-Type: text/plain; charset=utf-8
Content-Length: 14
Connection: close

Hello, World!
--- END ---
```

## How it works

`server.s` is a single Mach-O entry point (`_main`) that runs one synchronous accept loop:

```
socket → setsockopt(SO_REUSEADDR) → bind → listen
  └── accept → read → log → write(response) → close → ...
```

Syscalls follow the Darwin/arm64 convention: number in `x16`, arguments in `x0`–`x5`, trap with `svc #0x80`. Long-lived state lives in callee-saved registers (`x19` = listen fd, `x20` = client fd, `x21` = bytes read).

The response, log markers, and `sockaddr_in` are precomputed byte blobs in `__DATA`. The port (`8080`) is hardcoded big-endian as `0x1f, 0x90`; the response body length is hardcoded in the `Content-Length` header. Edits to either need to be kept in sync.

## Limitations

This is a learning exercise, not a production server:

- single-threaded, one connection at a time
- no HTTP parsing — the request is read once into a 4 KB buffer and logged verbatim
- no routing, no keep-alive, no TLS
- the response is a fixed string regardless of method or path
- macOS / arm64 only (the syscall numbers and `svc` trap are Darwin-specific)
