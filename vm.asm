; StopNext (.sn) - VM Core Execution Loop & Assignments
default rel

extern code_buf
extern out_buf
extern print_err_vm
extern exec_mode
extern Sleep

extern vm_eval_expr
extern vm_flush_now
extern vm_read_line

extern vm_exec_print
extern vm_handle_prompt

extern vm_exec_if
extern vm_exec_while
extern vm_skip_ws
extern cur_indent
extern blk_indent

extern vm_is_alpha
extern vm_read_ident
extern vm_find_or_create_var
extern var_types
extern var_nums
extern var_strs

extern vm_try_path_stmt
extern vm_try_var_method
extern vm_try_path_rhs

global run_vm
global vm_loop

section .text

run_vm:
    push rbx
    push rsi
    push rdi
    push r12

    mov dword [blk_indent], 0
    lea rsi, [code_buf]
    lea rdi, [out_buf]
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

    ; If inside an indented Python block, stop if current line dedented below blk_indent
    mov eax, [blk_indent]
    test eax, eax
    jz .dispatch
    cmp [cur_indent], eax
    jl .vm_ret

.dispatch:
    ; Check "from "
    cmp dword [rsi], 0x6D6F7266 ; "from"
    jne .chk_import
    cmp byte [rsi + 4], ' '
    je .exec_import_line

.chk_import:
    ; Check "import "
    cmp dword [rsi], 0x6F706D69 ; "impo"
    jne .chk_print
    cmp word [rsi + 4], 0x7472  ; "rt"
    jne .chk_print
    cmp byte [rsi + 6], ' '
    je .exec_import_line

.chk_print:
    ; Check "print("
    cmp dword [rsi], 0x6E697270 ; "prin"
    jne .chk_wait
    cmp word [rsi + 4], 0x2874  ; "t("
    jne .chk_wait
    call vm_exec_print
    jmp vm_loop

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
    je .do_if
    cmp al, '('
    jne .chk_while
.do_if:
    call vm_exec_if
    jmp vm_loop

.chk_while:
    cmp dword [rsi], 0x6C696877 ; "whil"
    jne .chk_path_stmt
    cmp byte [rsi + 4], 'e'
    jne .chk_path_stmt
    mov al, [rsi + 5]
    cmp al, ' '
    je .do_while
    cmp al, '('
    jne .chk_path_stmt
.do_while:
    call vm_exec_while
    jmp vm_loop

.chk_path_stmt:
    call vm_try_path_stmt
    test eax, eax
    jnz vm_loop

.chk_assign:
    call vm_is_alpha
    test eax, eax
    jz near .fallback_raw_text

    .chk_assign:
    mov al, [rsi]
    call vm_is_alpha

    call vm_read_ident
    call vm_find_or_create_var

    call vm_skip_ws
    cmp byte [rsi], '.'
    jne .chk_eq
    call vm_try_var_method
    jmp vm_loop

.chk_eq:
    cmp byte [rsi], '='
    jne near .fallback_raw_text
    inc rsi
    call vm_skip_ws

    cmp byte [rsi], '"'
    je .assign_str_lit

    cmp dword [rsi], 0x75706E69 ; "inpu"
    jne .chk_path_rhs
    cmp word [rsi + 4], 0x2874  ; "t("
    jne .chk_path_rhs

    add rsi, 6
    call vm_handle_prompt
    lea rcx, [var_types]
    mov byte [rcx + r12], 1
    mov rax, r12
    shl rax, 8
    lea rdx, [var_strs]
    add rdx, rax
    call vm_read_line
    jmp vm_loop

.chk_path_rhs:
    call vm_try_path_rhs
    test eax, eax
    jnz vm_loop

.assign_num:
    call vm_eval_expr
    lea rcx, [var_types]
    mov byte [rcx + r12], 0
    lea rcx, [var_nums]
    movsd [rcx + r12 * 8], xmm0
    jmp vm_loop

.assign_str_lit:
    inc rsi
    lea rcx, [var_types]
    mov byte [rcx + r12], 1
    mov rax, r12
    shl rax, 8
    lea rdx, [var_strs]
    add rdx, rax
    xor ecx, ecx
.asl_loop:
    mov al, [rsi]
    test al, al
    jz print_err_vm
    cmp al, '"'
    je .asl_done
    cmp ecx, 254
    jge .asl_skip
    mov [rdx + rcx], al
    inc ecx
.asl_skip:
    inc rsi
    jmp .asl_loop
.asl_done:
    mov byte [rdx + rcx], 0
    inc rsi
    jmp vm_loop

.exec_import_line:
    mov al, [rsi]
    test al, al
    jz .vm_ret
    cmp al, 10
    je .imp_done
    cmp al, ';'
    je .imp_done
    inc rsi
    jmp .exec_import_line
.imp_done:
    inc rsi
    jmp vm_loop

.exec_wait:
    add rsi, 5
    call vm_eval_expr
    cvttsd2si rax, xmm0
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

.fallback_raw_text:
    cmp byte [exec_mode], 1
    je print_err_vm
    ; If decoded layer isn't code (e.g. double-encoded "H"), output raw code_buf directly
    lea rsi, [code_buf]
    lea rdi, [out_buf]
.frt_copy:
    lodsb
    test al, al
    jz .vm_ret
    stosb
    jmp .frt_copy

.vm_ret:
    ret
