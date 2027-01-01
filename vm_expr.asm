; StopNext (.sn) - SSE2 Floating-Point Expression & Condition Evaluator
default rel

extern print_err_vm
extern vm_skip_ws
extern vm_find_var
extern vm_read_ident
extern vm_handle_prompt
extern var_types
extern var_nums
extern vm_read_line
extern vm_parse_float
extern vm_gen_rand

global vm_eval_expr
global vm_eval_cond

section .bss
    temp_in     resb 256

section .data
    ten_const   dq 10.0
    zero_const  dq 0.0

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
    sub rsp, 16
    movsd [rsp], xmm0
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
    movapd xmm1, xmm0
    pop rcx
    movsd xmm0, [rsp]
    add rsp, 16

    ucomisd xmm0, xmm1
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
    sete al
    jmp .c_done
.c_ne:
    setne al
    jmp .c_done
.c_le:
    setbe al
    jmp .c_done
.c_ge:
    setae al
    jmp .c_done
.c_lt:
    setb al
    jmp .c_done
.c_gt:
    seta al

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

; Evaluates expression -> double in xmm0
vm_eval_expr:
    call vm_eval_term
.expr_loop:
    sub rsp, 16
    movsd [rsp], xmm0
    call vm_skip_ws
    mov al, [rsi]
    cmp al, '+'
    je .do_add
    cmp al, '-'
    je .do_sub
    movsd xmm0, [rsp]
    add rsp, 16
    ret
.do_add:
    inc rsi
    call vm_eval_term
    movsd xmm1, [rsp]
    add rsp, 16
    addsd xmm0, xmm1
    jmp .expr_loop
.do_sub:
    inc rsi
    call vm_eval_term
    movapd xmm1, xmm0
    movsd xmm0, [rsp]
    add rsp, 16
    subsd xmm0, xmm1
    jmp .expr_loop

vm_eval_term:
    call vm_eval_factor
.term_loop:
    sub rsp, 16
    movsd [rsp], xmm0
    call vm_skip_ws
    mov al, [rsi]
    cmp al, '*'
    je .do_mul
    cmp al, '/'
    je .do_div
    movsd xmm0, [rsp]
    add rsp, 16
    ret
.do_mul:
    inc rsi
    call vm_eval_factor
    movsd xmm1, [rsp]
    add rsp, 16
    mulsd xmm0, xmm1
    jmp .term_loop
.do_div:
    inc rsi
    call vm_eval_factor
    movapd xmm1, xmm0
    ucomisd xmm1, [zero_const]
    je print_err_vm
    movsd xmm0, [rsp]
    add rsp, 16
    divsd xmm0, xmm1
    jmp .term_loop

; Factor: (expr) | int(expr) | float(expr) | Decimal(expr) | input("...") | random.randint(a,b) | rand(n) | -factor | var | number
vm_eval_factor:
    call vm_skip_ws
    mov al, [rsi]
    cmp al, '('
    jne .chk_int
    inc rsi
    call vm_eval_expr
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    ret

.chk_int:
    ; Check "int("
    cmp dword [rsi], 0x28746E69 ; "int("
    jne .chk_float
    add rsi, 4
    call vm_eval_expr
    cvttsd2si rax, xmm0
    cvtsi2sd xmm0, rax
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    ret

.chk_float:
    ; Check "float("
    cmp dword [rsi], 0x616F6C66 ; "floa"
    jne .chk_decimal
    cmp word [rsi + 4], 0x2874  ; "t("
    jne .chk_decimal
    add rsi, 6
    call vm_eval_expr
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    ret

.chk_decimal:
    ; Check "Decimal("
    cmp dword [rsi], 0x69636544 ; "Deci"
    jne .chk_input
    cmp dword [rsi + 4], 0x286C616D ; "mal("
    jne .chk_input
    add rsi, 8
    call vm_skip_ws
    cmp byte [rsi], '"'
    jne .dec_expr
    inc rsi
    mov rcx, rsi
    call vm_parse_float
    mov rsi, rcx
    cmp byte [rsi], '"'
    jne print_err_vm
    inc rsi
    jmp .dec_close
.dec_expr:
    call vm_eval_expr
.dec_close:
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    ret

.chk_input:
    ; Check "input("
    cmp dword [rsi], 0x75706E69 ; "inpu"
    jne .chk_randint
    cmp word [rsi + 4], 0x2874  ; "t("
    jne .chk_randint

    add rsi, 6
    call vm_handle_prompt
    lea rdx, [temp_in]
    call vm_read_line
    lea rcx, [temp_in]
    call vm_parse_float
    ret

.chk_randint:
    ; Check "random.randint(" (15 bytes)
    cmp dword [rsi], 0x646E6172 ; "rand"
    jne .chk_rand
    cmp dword [rsi + 4], 0x722E6D6F ; "om.r"
    jne .chk_rand
    cmp dword [rsi + 8], 0x69646E61 ; "andi"
    jne .chk_rand
    cmp word [rsi + 12], 0x746E ; "nt"
    jne .chk_rand
    cmp byte [rsi + 14], '('
    jne .chk_rand

    add rsi, 15                 ; skip "random.randint("
    call vm_eval_expr
    cvttsd2si rax, xmm0
    push rax                    ; save min (a)
    call vm_skip_ws
    cmp byte [rsi], ','
    jne print_err_vm
    inc rsi                     ; consume ','
    call vm_eval_expr
    cvttsd2si rbx, xmm0         ; rbx = max (b)
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi                     ; consume ')'

    pop rax                     ; rax = min (a)
    mov rcx, rbx
    sub rcx, rax
    inc rcx                     ; range = b - a + 1
    cmp rcx, 1
    jl print_err_vm
    push rax                    ; save min (a)
    call vm_gen_rand            ; rax in [0, b - a]
    pop rdx                     ; rdx = min (a)
    add rax, rdx                ; rax in [a, b]
    cvtsi2sd xmm0, rax
    ret

.chk_rand:
    ; Check "rand("
    cmp dword [rsi], 0x646E6172 ; "rand"
    jne .chk_neg
    cmp byte [rsi + 4], '('
    jne .chk_neg

    add rsi, 5
    call vm_eval_expr
    cvttsd2si rax, xmm0
    cmp rax, 1
    jl print_err_vm
    push rax
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    pop rcx
    call vm_gen_rand
    cvtsi2sd xmm0, rax
    ret

.chk_neg:
    cmp al, '-'
    jne .chk_var
    inc rsi
    call vm_eval_factor
    movsd xmm1, [zero_const]
    subsd xmm1, xmm0
    movapd xmm0, xmm1
    ret

.chk_var:
    cmp al, '_'
    je .do_var
    cmp al, 'a'
    jl .chk_cap_v
    cmp al, 'z'
    jle .do_var
.chk_cap_v:
    cmp al, 'A'
    jl .chk_num
    cmp al, 'Z'
    jg .chk_num
.do_var:
    call vm_read_ident
    call vm_find_var
    cmp rax, -1
    je print_err_vm
    lea rcx, [var_types]
    cmp byte [rcx + rax], 0
    jne print_err_vm
    lea rcx, [var_nums]
    movsd xmm0, [rcx + rax * 8]
    ret

.chk_num:
    cmp al, '0'
    jl print_err_vm
    cmp al, '9'
    jg print_err_vm

    mov rcx, rsi
    call vm_parse_float
    mov rsi, rcx
    ret
