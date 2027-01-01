; StopNext (.sn) - Built-in Scripting Virtual Machine (with real-time flush & wait)
default rel

extern code_buf
extern out_buf
extern bytes_io
extern print_err_vm
extern GetStdHandle
extern WriteFile
extern Sleep

global run_vm

section .bss
    num_buf     resb 32         ; Integer-to-ASCII scratch buffer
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
    js print_err_vm             ; negative wait time not allowed
    push rax

    call vm_skip_ws
    cmp byte [rsi], '('
    jne print_err_vm
    inc rsi                     ; consume '(' before unit
    call vm_skip_ws

    ; Check "(ms)" vs "(s)"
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
    imul rax, 1000              ; convert seconds -> milliseconds

.finish_wait:
    push rax                    ; save milliseconds on stack
    call vm_skip_ws
    cmp byte [rsi], ')'         ; closing ')' of (ms) or (s)
    jne print_err_vm
    inc rsi
    call vm_skip_ws
    cmp byte [rsi], ')'         ; closing ')' of wait(...)
    jne print_err_vm
    inc rsi

    ; Flush any pending print() output BEFORE sleeping so user sees it live!
    call vm_flush_now

    ; Call Windows Sleep(ecx = milliseconds)
    pop rcx
    push rsi
    push rdi
    sub rsp, 32                 ; Windows x64 shadow space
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

; --- VM Helpers ---
vm_flush_now:
    lea rax, [out_buf]
    sub rdi, rax
    test rdi, rdi
    jz .flush_done

    push rsi
    mov r8d, edi
    sub rsp, 40                 ; 32 shadow + 8 alignment (with push rsi = 16-byte aligned)
    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [out_buf]
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile
    add rsp, 40
    pop rsi

.flush_done:
    lea rdi, [out_buf]          ; reset output buffer cursor
    ret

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

vm_eval_cond:
    call vm_skip_ws
    cmp byte [rsi], '('
    sete bl
    jne .no_lp
    inc rsi
.no_lp:
    push rbx
    call vm_eval_expr
    push rax
    call vm_skip_ws

    mov ax, [rsi]
    cmp ax, 0x3D3D              ; "=="
    je .op_eq
    cmp ax, 0x3D21              ; "!="
    je .op_ne
    cmp ax, 0x3D3C              ; "<="
    je .op_le
    cmp ax, 0x3D3E              ; ">="
    je .op_ge
    cmp al, '<'
    je .op_lt
    cmp al, '>'
    je .op_gt
    jmp print_err_vm

.op_eq:
    add rsi, 2
    mov ecx, 1
    jmp .eval_rhs
.op_ne:
    add rsi, 2
    mov ecx, 2
    jmp .eval_rhs
.op_le:
    add rsi, 2
    mov ecx, 3
    jmp .eval_rhs
.op_ge:
    add rsi, 2
    mov ecx, 4
    jmp .eval_rhs
.op_lt:
    inc rsi
    mov ecx, 5
    jmp .eval_rhs
.op_gt:
    inc rsi
    mov ecx, 6

.eval_rhs:
    push rcx
    call vm_eval_expr
    mov rdx, rax
    pop rcx
    pop rax

    cmp ecx, 1
    je .c_eq
    cmp ecx, 2
    je .c_ne
    cmp ecx, 3
    je .c_le
    cmp ecx, 4
    je .c_ge
    cmp ecx, 5
    je .c_lt
    cmp ecx, 6
    je .c_gt

.c_eq:
    cmp rax, rdx
    sete al
    jmp .c_done
.c_ne:
    cmp rax, rdx
    setne al
    jmp .c_done
.c_le:
    cmp rax, rdx
    setle al
    jmp .c_done
.c_ge:
    cmp rax, rdx
    setge al
    jmp .c_done
.c_lt:
    cmp rax, rdx
    setl al
    jmp .c_done
.c_gt:
    cmp rax, rdx
    setg al

.c_done:
    movzx rax, al
    pop rbx
    test bl, bl
    jz .cond_ret
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
.cond_ret:
    ret

vm_eval_expr:
    call vm_eval_term
.expr_loop:
    push rax
    call vm_skip_ws
    mov al, [rsi]
    cmp al, '+'
    je .do_add
    cmp al, '-'
    je .do_sub
    pop rax
    ret
.do_add:
    inc rsi
    call vm_eval_term
    mov rdx, rax
    pop rax
    add rax, rdx
    jmp .expr_loop
.do_sub:
    inc rsi
    call vm_eval_term
    mov rdx, rax
    pop rax
    sub rax, rdx
    jmp .expr_loop

vm_eval_term:
    call vm_eval_factor
.term_loop:
    push rax
    call vm_skip_ws
    mov al, [rsi]
    cmp al, '*'
    je .do_mul
    cmp al, '/'
    je .do_div
    pop rax
    ret
.do_mul:
    inc rsi
    call vm_eval_factor
    mov rdx, rax
    pop rax
    imul rax, rdx
    jmp .term_loop
.do_div:
    inc rsi
    call vm_eval_factor
    mov rcx, rax
    pop rax
    test rcx, rcx
    jz print_err_vm
    cqo
    idiv rcx
    jmp .term_loop

vm_eval_factor:
    call vm_skip_ws
    mov al, [rsi]
    cmp al, '('
    jne .chk_var
    inc rsi
    call vm_eval_expr
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    ret
.chk_var:
    cmp al, 'a'
    jl .chk_num
    cmp al, 'z'
    jg .chk_num
    movzx rax, al
    sub rax, 'a'
    inc rsi
    lea rcx, [vars]
    mov rax, [rcx + rax * 8]
    ret
.chk_num:
    cmp al, '0'
    jl print_err_vm
    cmp al, '9'
    jg print_err_vm
    xor rax, rax
.num_loop:
    movzx rcx, byte [rsi]
    cmp cl, '0'
    jl .num_done
    cmp cl, '9'
    jg .num_done
    sub cl, '0'
    imul rax, 10
    add rax, rcx
    inc rsi
    jmp .num_loop
.num_done:
    ret

vm_write_int:
    test rax, rax
    jns .pos_int
    mov byte [rdi], '-'
    inc rdi
    neg rax
.pos_int:
    lea rbx, [num_buf + 31]
    mov rcx, 10
.div_loop:
    xor rdx, rdx
    div rcx
    add dl, '0'
    mov [rbx], dl
    dec rbx
    test rax, rax
    jnz .div_loop
.copy_digits:
    inc rbx
    lea rcx, [num_buf + 32]
    cmp rbx, rcx
    jge .int_done
    mov al, [rbx]
    mov [rdi], al
    inc rdi
    jmp .copy_digits
.int_done:
    ret
