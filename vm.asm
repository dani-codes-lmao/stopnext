; StopNext (.sn) - VM Core Execution Loop & Control Flow
default rel

extern code_buf
extern out_buf
extern print_err_vm
extern Sleep

extern vm_eval_expr
extern vm_eval_cond
extern vm_flush_now
extern vm_write_int

global run_vm
global vm_loop
global vm_skip_ws
global vars

section .bss
    vars        resq 26         ; 26 signed 64-bit variables (a-z)

section .text

; Executes code_buf and writes stdout into out_buf
; Output: rax = remaining output byte length
run_vm:
    push rbx
    push rsi
    push rdi
    push r12

    lea rsi, [code_buf]         ; rsi = VM instruction pointer
    lea rdi, [out_buf]          ; rdi = VM output pointer
    call vm_loop

    lea rax, [out_buf]
    sub rdi, rax
    mov rax, rdi

    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

vm_loop:
    call vm_skip_ws
    mov al, [rsi]
    test al, al
    jz .vm_ret

    cmp al, '}'
    je .vm_ret

    ; Check "print("
    cmp dword [rsi], 0x6E697270 ; "prin"
    jne .chk_wait
    cmp word [rsi + 4], 0x2874  ; "t("
    je .exec_print

.chk_wait:
    ; Check "wait("
    cmp dword [rsi], 0x74696177 ; "wait"
    jne .chk_if
    cmp byte [rsi + 4], '('
    je .exec_wait

.chk_if:
    cmp word [rsi], 0x6669      ; "if"
    jne .chk_while
    mov al, [rsi + 2]
    cmp al, ' '
    je .exec_if
    cmp al, '('
    je .exec_if

.chk_while:
    cmp dword [rsi], 0x6C696877 ; "whil"
    jne .chk_assign
    cmp byte [rsi + 4], 'e'
    jne .chk_assign
    mov al, [rsi + 5]
    cmp al, ' '
    je .exec_while
    cmp al, '('
    je .exec_while

.chk_assign:
    mov al, [rsi]
    cmp al, 'a'
    jl print_err_vm
    cmp al, 'z'
    jg print_err_vm

    mov rbx, rsi
    inc rsi
    call vm_skip_ws
    cmp byte [rsi], '='
    jne print_err_vm
    inc rsi

    movzx r12, byte [rbx]
    sub r12, 'a'
    call vm_eval_expr
    lea rcx, [vars]
    mov [rcx + r12 * 8], rax
    jmp vm_loop

.exec_print:
    add rsi, 6
    call vm_skip_ws
    cmp byte [rsi], '"'
    je .print_str

    call vm_eval_expr
    call vm_write_int
    jmp .print_end

.print_str:
    inc rsi
.pstr_loop:
    mov al, [rsi]
    test al, al
    jz print_err_vm
    cmp al, '"'
    je .pstr_done
    cmp al, '\'
    jne .pstr_char
    cmp byte [rsi + 1], 'n'
    jne .pstr_char
    mov byte [rdi], 13
    inc rdi
    mov byte [rdi], 10
    inc rdi
    add rsi, 2
    jmp .pstr_loop
.pstr_char:
    stosb
    inc rsi
    jmp .pstr_loop
.pstr_done:
    inc rsi

.print_end:
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    mov byte [rdi], 13
    inc rdi
    mov byte [rdi], 10
    inc rdi
    jmp vm_loop

; --- wait(100(ms)) or wait(1(s)) ---
.exec_wait:
    add rsi, 5                  ; skip "wait("
    call vm_eval_expr           ; rax = duration value
    test rax, rax
    js print_err_vm
    push rax

    call vm_skip_ws
    cmp byte [rsi], '('
    jne print_err_vm
    inc rsi
    call vm_skip_ws

    cmp word [rsi], 0x736D      ; "ms"
    je .unit_ms
    cmp byte [rsi], 's'
    je .unit_s
    pop rax
    jmp print_err_vm

.unit_ms:
    add rsi, 2
    pop rax
    jmp .finish_wait

.unit_s:
    inc rsi
    pop rax
    imul rax, 1000

.finish_wait:
    push rax
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi

    call vm_flush_now

    pop rcx
    push rsi
    push rdi
    sub rsp, 32
    call Sleep
    add rsp, 32
    pop rdi
    pop rsi
    jmp vm_loop

.exec_if:
    add rsi, 2
    call vm_eval_cond
    push rax
    call vm_skip_ws
    cmp byte [rsi], '{'
    jne print_err_vm
    inc rsi
    pop rax
    test rax, rax
    jz .if_false

    call vm_exec_block
    call vm_skip_ws
    cmp dword [rsi], 0x65736C65 ; "else"
    jne vm_loop
    add rsi, 4
    call vm_skip_ws
    cmp byte [rsi], '{'
    jne print_err_vm
    call vm_skip_block
    jmp vm_loop

.if_false:
    dec rsi
    call vm_skip_block
    call vm_skip_ws
    cmp dword [rsi], 0x65736C65 ; "else"
    jne vm_loop
    add rsi, 4
    call vm_skip_ws
    cmp byte [rsi], '{'
    jne print_err_vm
    inc rsi
    call vm_exec_block
    jmp vm_loop

.exec_while:
    add rsi, 5
    push rsi
.while_iter:
    mov rsi, [rsp]
    call vm_eval_cond
    test rax, rax
    jz .while_done
    call vm_skip_ws
    cmp byte [rsi], '{'
    jne print_err_vm
    inc rsi
    call vm_exec_block
    jmp .while_iter
.while_done:
    pop rax
    call vm_skip_ws
    cmp byte [rsi], '{'
    jne print_err_vm
    call vm_skip_block
    jmp vm_loop

.vm_ret:
    ret

; --- Block & Whitespace Helpers ---
vm_skip_ws:
    mov al, [rsi]
    cmp al, ' '
    je .ws_next
    cmp al, 9
    je .ws_next
    cmp al, 10
    je .ws_next
    cmp al, 13
    je .ws_next
    cmp al, ';'
    je .ws_next
    ret
.ws_next:
    inc rsi
    jmp vm_skip_ws

vm_exec_block:
    call vm_loop
    cmp byte [rsi], '}'
    jne print_err_vm
    inc rsi
    ret

vm_skip_block:
    inc rsi
    mov ecx, 1
.sb_loop:
    mov al, [rsi]
    test al, al
    jz print_err_vm
    inc rsi
    cmp al, '{'
    je .sb_inc
    cmp al, '}'
    je .sb_dec
    jmp .sb_loop
.sb_inc:
    inc ecx
    jmp .sb_loop
.sb_dec:
    dec ecx
    jnz .sb_loop
    ret
