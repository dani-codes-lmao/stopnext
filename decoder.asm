; StopNext (.sn) - Strict Single-Block Base-2 Decoder
default rel

extern in_buf
extern code_buf
extern print_err_syn

global decode_sn

section .text

; Input:  ecx = raw byte length in in_buf
; Output: rax = decoded byte length in code_buf
decode_sn:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14

    mov eax, ecx

    ; Strip trailing \r or \n at EOF
.strip_eof:
    test eax, eax
    jz .decode_start
    lea rcx, [in_buf]
    mov cl, [rcx + rax - 1]
    cmp cl, 10
    je .dec_len
    cmp cl, 13
    je .dec_len
    jmp .decode_start
.dec_len:
    dec eax
    jmp .strip_eof

.decode_start:
    mov r12d, eax               ; r12 = length of .sn code
    xor r13, r13                ; r13 = input offset
    xor r14, r14                ; r14 = decoded code length
    xor bl, bl                  ; bl  = Base-2 state (0/1)
    xor cl, cl                  ; cl  = bit counter (0..7)
    xor dl, dl                  ; dl  = byte accumulator
    lea rsi, [in_buf]
    lea rdi, [code_buf]

.decode_loop:
    cmp r13, r12
    jge .decode_done

    mov rax, r12
    sub rax, r13
    cmp rax, 4
    jl print_err_syn

    mov eax, dword [rsi + r13]
    cmp eax, 0x7478656E         ; "next"
    je .cmd_next
    cmp eax, 0x706F7473         ; "stop"
    je .cmd_stop
    jmp print_err_syn

.cmd_next:
    mov bl, 1
    add r13, 4
    jmp .decode_loop

.cmd_stop:
    shl dl, 1
    or dl, bl
    xor bl, bl
    add r13, 4
    inc cl
    cmp cl, 8
    jl .decode_loop

    mov [rdi + r14], dl
    inc r14
    xor cl, cl
    xor dl, dl
    jmp .decode_loop

.decode_done:
    mov byte [rdi + r14], 0     ; Null-terminate decoded source
    mov rax, r14

    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
