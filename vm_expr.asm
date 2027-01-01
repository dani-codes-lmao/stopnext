; StopNext (.sn) - Expression & Condition Parser
default rel

extern print_err_vm
extern vm_skip_ws
extern vars
extern vm_read_input
extern vm_gen_rand

global vm_eval_expr
global vm_eval_cond

section .text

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

; Evaluate factor: (expr) | input() | rand(expr) | -factor | var | number
vm_eval_factor:
    call vm_skip_ws
    mov al, [rsi]
    cmp al, '('
    jne .chk_input
    inc rsi
    call vm_eval_expr
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    ret

.chk_input:
    cmp dword [rsi], 0x75706E69 ; "inpu"
    jne .chk_rand
    cmp word [rsi + 4], 0x2874  ; "t("
    jne .chk_rand

    add rsi, 6
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    jmp vm_read_input

.chk_rand:
    cmp dword [rsi], 0x646E6172 ; "rand"
    jne .chk_neg
    cmp byte [rsi + 4], '('
    jne .chk_neg

    add rsi, 5
    call vm_eval_expr           ; rax = max (exclusive)
    cmp rax, 1
    jl print_err_vm
    push rax
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    pop rcx                     ; pass max in rcx to vm_gen_rand
    jmp vm_gen_rand

.chk_neg:
    cmp al, '-'
    jne .chk_var
    inc rsi
    call vm_eval_factor
    neg rax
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
