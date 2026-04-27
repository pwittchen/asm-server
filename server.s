// Basic HTTP/1.1 web server in ARM64 assembly for macOS (Darwin).
// Uses raw BSD syscalls via `svc #0x80`. Listens on 0.0.0.0:8080
// and replies "Hello, World!" to every connection.
//
// Calling convention for Darwin/arm64 syscalls:
//   x16 = syscall number, x0..x5 = args, return in x0, carry flag = error.

.section __TEXT,__text
.global _main
.align 4

// ---- syscall numbers ----
.equ SYS_exit,        1
.equ SYS_read,        3
.equ SYS_write,       4
.equ SYS_close,       6
.equ SYS_accept,      30
.equ SYS_socket,      97
.equ SYS_bind,        104
.equ SYS_setsockopt,  105
.equ SYS_listen,      106

.equ STDERR,          2
.equ REQ_BUF_SIZE,    4096

// ---- socket constants ----
.equ AF_INET,         2
.equ SOCK_STREAM,     1
.equ SOL_SOCKET,      0xffff
.equ SO_REUSEADDR,    0x0004

_main:
    // socket(AF_INET, SOCK_STREAM, 0)
    mov     x0, #AF_INET
    mov     x1, #SOCK_STREAM
    mov     x2, #0
    mov     x16, #SYS_socket
    svc     #0x80
    mov     x19, x0                 // x19 = listen fd

    // setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, 4)
    mov     x0, x19
    mov     x1, #SOL_SOCKET
    mov     x2, #SO_REUSEADDR
    adrp    x3, one@PAGE
    add     x3, x3, one@PAGEOFF
    mov     x4, #4
    mov     x16, #SYS_setsockopt
    svc     #0x80

    // bind(fd, &sockaddr, 16)
    mov     x0, x19
    adrp    x1, sockaddr@PAGE
    add     x1, x1, sockaddr@PAGEOFF
    mov     x2, #16
    mov     x16, #SYS_bind
    svc     #0x80

    // listen(fd, 16)
    mov     x0, x19
    mov     x1, #16
    mov     x16, #SYS_listen
    svc     #0x80

accept_loop:
    // accept(fd, NULL, NULL)
    mov     x0, x19
    mov     x1, #0
    mov     x2, #0
    mov     x16, #SYS_accept
    svc     #0x80
    cmp     x0, #0
    b.lt    accept_loop             // retry on error
    mov     x20, x0                 // x20 = client fd

    // read(client_fd, request_buf, REQ_BUF_SIZE)
    mov     x0, x20
    adrp    x1, request_buf@PAGE
    add     x1, x1, request_buf@PAGEOFF
    mov     x2, #REQ_BUF_SIZE
    mov     x16, #SYS_read
    svc     #0x80
    mov     x21, x0                 // x21 = bytes read

    // write(STDERR, log_req, log_req_len)
    mov     x0, #STDERR
    adrp    x1, log_req@PAGE
    add     x1, x1, log_req@PAGEOFF
    mov     x2, #log_req_len
    mov     x16, #SYS_write
    svc     #0x80

    // if bytes_read > 0: write(STDERR, request_buf, bytes_read)
    cmp     x21, #0
    b.le    log_response
    mov     x0, #STDERR
    adrp    x1, request_buf@PAGE
    add     x1, x1, request_buf@PAGEOFF
    mov     x2, x21
    mov     x16, #SYS_write
    svc     #0x80

log_response:
    // write(STDERR, log_res, log_res_len)
    mov     x0, #STDERR
    adrp    x1, log_res@PAGE
    add     x1, x1, log_res@PAGEOFF
    mov     x2, #log_res_len
    mov     x16, #SYS_write
    svc     #0x80

    // write(STDERR, response, response_len) — mirror response to log
    mov     x0, #STDERR
    adrp    x1, response@PAGE
    add     x1, x1, response@PAGEOFF
    mov     x2, #response_len
    mov     x16, #SYS_write
    svc     #0x80

    // write(STDERR, log_end, log_end_len)
    mov     x0, #STDERR
    adrp    x1, log_end@PAGE
    add     x1, x1, log_end@PAGEOFF
    mov     x2, #log_end_len
    mov     x16, #SYS_write
    svc     #0x80

    // write(client_fd, response, response_len)
    mov     x0, x20
    adrp    x1, response@PAGE
    add     x1, x1, response@PAGEOFF
    mov     x2, #response_len
    mov     x16, #SYS_write
    svc     #0x80

    // close(client_fd)
    mov     x0, x20
    mov     x16, #SYS_close
    svc     #0x80

    b       accept_loop

.section __DATA,__data
.align 3

one:
    .long   1

// struct sockaddr_in { u8 len; u8 family; u16 port_be; u32 addr; u8 zero[8]; }
sockaddr:
    .byte   16                      // sin_len
    .byte   AF_INET                 // sin_family
    .byte   0x1f, 0x90              // sin_port = 8080 (big-endian)
    .long   0                       // sin_addr = INADDR_ANY
    .quad   0                       // sin_zero[8]

response:
    .ascii  "HTTP/1.1 200 OK\r\n"
    .ascii  "Content-Type: text/plain; charset=utf-8\r\n"
    .ascii  "Content-Length: 14\r\n"
    .ascii  "Connection: close\r\n"
    .ascii  "\r\n"
    .ascii  "Hello, World!\n"
response_end:
.equ response_len, response_end - response

log_req:
    .ascii  "\n>>> REQUEST >>>\n"
log_req_end:
.equ log_req_len, log_req_end - log_req

log_res:
    .ascii  "\n<<< RESPONSE <<<\n"
log_res_end:
.equ log_res_len, log_res_end - log_res

log_end:
    .ascii  "--- END ---\n"
log_end_end:
.equ log_end_len, log_end_end - log_end

.section __DATA,__bss
.align 3
request_buf:
    .space  4096
