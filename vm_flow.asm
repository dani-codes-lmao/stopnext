; StopNext (.sn) - Control Flow (if / elif / else & while)
default rel

extern print_err_vm
extern vm_eval_cond
extern vm_skip_ws
extern cur_indent
extern vm_exec_py_block
extern vm_skip_py_block
extern vm_exec_brace_block
extern vm_skip_brace_block

global vm_exec_if
global vm_exec_while

section .text

; --- if / elif / else (supports both Python ':' indentation and '{ }') ---
vm_exec_if:
    mov eax, [cur_indent]
    push rax                    ; save if-statement base indent on stack
    add rsi, 2

.if_eval_branch:
    call vm_eval_cond
    push rax
    call vm_skip_ws
    pop rax

    cmp byte [rsi], ':'
    je .if_py_branch
    cmp byte [rsi], '{'
    jne print_err_vm

    ; Brace-style { ... }
    inc rsi
    test rax, rax
    jz .if_brace_false
    call vm_exec_brace_block
    jmp .if_brace_skip_tail

.if_brace_false:
    dec rsi
    call vm_skip_brace_block
    call vm_skip_ws
    cmp dword [rsi], 0x66696C65 ; "elif"
    jne .if_brace_chk_else
    mov al, [rsi + 4]
    cmp al, ' '
    je .if_brace_elif
    cmp al, '('
    jne .if_brace_chk_else
.if_brace_elif:
    add rsi, 4
    jmp .if_eval_branch

.if_brace_chk_else:
    cmp dword [rsi], 0x65736C65 ; "else"
    jne .if_done
    add rsi, 4
    call vm_skip_ws
    cmp byte [rsi], '{'
    jne print_err_vm
    inc rsi
    call vm_exec_brace_block
    jmp .if_done

.if_brace_skip_tail:
    call vm_skip_ws
    cmp dword [rsi], 0x66696C65 ; "elif"
    jne .if_brace_skip_else
    add rsi, 4
    call vm_eval_cond
    call vm_skip_ws
    cmp byte [rsi], '{'
    jne print_err_vm
    call vm_skip_brace_block
    jmp .if_brace_skip_tail
.if_brace_skip_else:
    cmp dword [rsi], 0x65736C65 ; "else"
    jne .if_done
    add rsi, 4
    call vm_skip_ws
    cmp byte [rsi], '{'
    jne print_err_vm
    call vm_skip_brace_block
    jmp .if_done

    ; Python indentation-style :
.if_py_branch:
    inc rsi                     ; consume ':'
    test rax, rax
    jz .if_py_false

    mov eax, [rsp]              ; base indent of this if/elif chain
    call vm_exec_py_block
    jmp .if_py_skip_tail

.if_py_false:
    mov eax, [rsp]              ; base indent
    call vm_skip_py_block
    call vm_skip_ws
    mov eax, [rsp]
    cmp [cur_indent], eax
    jne .if_done

    cmp dword [rsi], 0x66696C65 ; "elif"
    jne .if_py_chk_else
    mov al, [rsi + 4]
    cmp al, ' '
    je .if_py_elif
    cmp al, '('
    jne .if_py_chk_else
.if_py_elif:
    add rsi, 4
    jmp .if_eval_branch

.if_py_chk_else:
    cmp dword [rsi], 0x65736C65 ; "else"
    jne .if_done
    add rsi, 4
    call vm_skip_ws
    cmp byte [rsi], ':'
    jne print_err_vm
    inc rsi
    mov eax, [rsp]
    call vm_exec_py_block
    jmp .if_done

.if_py_skip_tail:
    call vm_skip_ws
    mov eax, [rsp]
    cmp [cur_indent], eax
    jne .if_done

    cmp dword [rsi], 0x66696C65 ; "elif"
    jne .if_py_skip_else
    add rsi, 4
    call vm_eval_cond
    call vm_skip_ws
    cmp byte [rsi], ':'
    jne print_err_vm
    inc rsi
    mov eax, [rsp]
    call vm_skip_py_block
    jmp .if_py_skip_tail

.if_py_skip_else:
    cmp dword [rsi], 0x65736C65 ; "else"
    jne .if_done
    add rsi, 4
    call vm_skip_ws
    cmp byte [rsi], ':'
    jne print_err_vm
    inc rsi
    mov eax, [rsp]
    call vm_skip_py_block

.if_done:
    pop rax                     ; discard base indent
    ret

; --- while (supports both Python ':' indentation and '{ }') ---
vm_exec_while:
    mov eax, [cur_indent]
    push rax                    ; [rsp + 8] = base indent
    add rsi, 5
    push rsi                    ; [rsp] = condition start pointer

.while_iter:
    mov rsi, [rsp]
    call vm_eval_cond
    test rax, rax
    jz .while_done
    call vm_skip_ws
    cmp byte [rsi], ':'
    je .while_py_body
    cmp byte [rsi], '{'
    jne print_err_vm
    inc rsi
    call vm_exec_brace_block
    jmp .while_iter

.while_py_body:
    inc rsi
    mov eax, [rsp + 8]
    call vm_exec_py_block
    jmp .while_iter

.while_done:
    pop rax                     ; discard condition pointer
    call vm_skip_ws
    cmp byte [rsi], ':'
    je .while_py_skip
    cmp byte [rsi], '{'
    jne print_err_vm
    call vm_skip_brace_block
    pop rax
    ret

.while_py_skip:
    inc rsi
    pop rax                     ; base indent
    call vm_skip_py_block
    ret
