; StopNext (.sn) - Formatted Output, f-Strings & Input Prompts
default rel

extern print_err_vm
extern vm_skip_ws
extern vm_eval_expr
extern vm_write_float
extern vm_read_ident
extern vm_find_var
extern var_types
extern var_nums
extern var_strs

global vm_exec_print
global vm_handle_prompt

section .text

; Executes print(...), print("..."), or print(f"...")
vm_exec_print:
    add rsi, 6                  ; skip "print("
    call vm_skip_ws

    ; Check f-string: f"..."
    cmp byte [rsi], 'f'
    jne .chk_pstr
    cmp byte [rsi + 1], '"'
    je .print_fstr

.chk_pstr:
    cmp byte [rsi], '"'
    je .print_str

    ; Print numeric expression
    call vm_eval_expr
    call vm_write_float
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
    jmp .print_end

.print_fstr:
    add rsi, 2                  ; skip f"
.fstr_loop:
    mov al, [rsi]
    test al, al
    jz print_err_vm
    cmp al, '"'
    je .fstr_done
    cmp al, '{'
    je .fstr_interp
    cmp al, '\'
    jne .fstr_char
    cmp byte [rsi + 1], 'n'
    jne .fstr_char
    mov byte [rdi], 13
    inc rdi
    mov byte [rdi], 10
    inc rdi
    add rsi, 2
    jmp .fstr_loop
.fstr_char:
    stosb
    inc rsi
    jmp .fstr_loop

.fstr_interp:
    inc rsi                     ; skip '{'
    call vm_skip_ws
    call vm_read_ident
    call vm_find_var            ; returns index in rax (-1 if not found)
    cmp rax, -1
    je print_err_vm
    mov r12, rax
    call vm_skip_ws
    cmp byte [rsi], '}'
    jne print_err_vm
    inc rsi                     ; skip '}'

    lea rcx, [var_types]
    cmp byte [rcx + r12], 1
    je .fstr_put_str

    ; Interpolate number
    lea rcx, [var_nums]
    movsd xmm0, [rcx + r12 * 8]
    call vm_write_float
    jmp .fstr_loop

.fstr_put_str:
    mov rax, r12
    shl rax, 8
    lea rcx, [var_strs]
    add rcx, rax
.fps_copy:
    mov al, [rcx]
    test al, al
    jz .fstr_loop
    stosb
    inc rcx
    jmp .fps_copy

.fstr_done:
    inc rsi                     ; skip closing '"'

.print_end:
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    mov byte [rdi], 13
    inc rdi
    mov byte [rdi], 10
    inc rdi
    ret

; Prints optional prompt inside input("...") and consumes closing ')'
vm_handle_prompt:
    call vm_skip_ws
    cmp byte [rsi], ')'
    je .hp_close
    cmp byte [rsi], '"'
    jne print_err_vm
    inc rsi
.hp_loop:
    mov al, [rsi]
    test al, al
    jz print_err_vm
    cmp al, '"'
    je .hp_str_end
    stosb
    inc rsi
    jmp .hp_loop
.hp_str_end:
    inc rsi
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
.hp_close:
    inc rsi                     ; consume ')'
    ret
