; StopNext (.sn) - VM Core Execution Loop & Control Flow
; Supports: # comments, from decimal import Decimal, multi-letter vars, strings, floats, print(f"..."), input("..."), wait(), if/else, while
default rel

extern code_buf
extern out_buf
extern print_err_vm
extern Sleep

extern vm_eval_expr
extern vm_eval_cond
extern vm_flush_now
extern vm_read_line

extern vm_exec_print
extern vm_handle_prompt

extern vm_is_alpha
extern vm_read_ident
extern vm_find_or_create_var
extern var_types
extern var_nums
extern var_strs

global run_vm
global vm_loop
global vm_skip_ws

section .text

run_vm:
    push rbx
    push rsi
    push rdi
    push r12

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

    ; Check "from " (e.g., "from decimal import Decimal")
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
    call vm_is_alpha
    test eax, eax
    jz print_err_vm

    call vm_read_ident          ; fills ident_buf
    call vm_find_or_create_var  ; returns var index in r12

    call vm_skip_ws
    cmp byte [rsi], '='
    jne print_err_vm
    inc rsi                     ; consume '='
    call vm_skip_ws

    ; Check if RHS is string literal "..."
    cmp byte [rsi], '"'
    je .assign_str_lit

    ; Check if RHS is input(...)
    cmp dword [rsi], 0x75706E69 ; "inpu"
    jne .assign_num
    cmp word [rsi + 4], 0x2874  ; "t("
    jne .assign_num

    ; Read string from input("prompt") into var_strs[r12]
    add rsi, 6                  ; skip "input("
    call vm_handle_prompt       ; prints prompt if present & consumes ')'
    lea rcx, [var_types]
    mov byte [rcx + r12], 1     ; mark as string
    mov rax, r12
    shl rax, 8
    lea rdx, [var_strs]
    add rdx, rax
    call vm_read_line           ; reads line into [rdx]
    jmp vm_loop

.assign_str_lit:
    inc rsi                     ; skip '"'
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
    inc rsi                     ; skip '"'
    jmp vm_loop

.assign_num:
    call vm_eval_expr           ; returns double in xmm0
    lea rcx, [var_types]
    mov byte [rcx + r12], 0     ; mark as number
    lea rcx, [var_nums]
    movsd [rcx + r12 * 8], xmm0
    jmp vm_loop

; --- Skip "from decimal import Decimal" line ---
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

; --- wait(100(ms)) or wait(1(s)) ---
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

; --- Whitespace & Block Helpers ---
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
    cmp al, '#'
    je .ws_comment
    ret
.ws_next:
    inc rsi
    jmp vm_skip_ws
.ws_comment:
    inc rsi
    mov al, [rsi]
    test al, al
    jz .ws_ret
    cmp al, 10
    je .ws_next
    jmp .ws_comment
.ws_ret:
    ret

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
