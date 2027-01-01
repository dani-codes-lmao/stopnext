; newstuff/hard_decoder.asm
default rel
bits 64

global decode_sn_hard

section .text

; rcx = src_ptr (null-terminated .sn input)
; rdx = dst_ptr (output buffer for decoded ASCII)
; returns rax = decoded byte count, or -1 on syntax/alignment error
decode_sn_hard:
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15

    mov rsi, rcx            ; src
    mov rdi, rdx            ; dst
    xor r12, r12            ; char_index = 0
    xor r13d, r13d          ; prev_byte = 0
    xor r14d, r14d          ; state = 0 (mod 2)
    xor r15d, r15d          ; bit_count = 0 (0..7)
    xor ebx, ebx            ; current_byte accumulator

    ; Strip trailing \r and \n at EOF by scanning length first
    mov rax, rsi
.find_end:
    cmp byte [rax], 0
    je .trim_loop
    inc rax
    jmp .find_end
.trim_loop:
    cmp rax, rsi
    jbe .parse_loop
    mov cl, [rax - 1]
    cmp cl, 10
    je .do_trim
    cmp cl, 13
    je .do_trim
    jmp .parse_loop
.do_trim:
    dec rax
    mov byte [rax], 0
    jmp .trim_loop

.parse_loop:
    mov al, [rsi]
    test al, al
    jz .eof_check

    ; Check "next" (0x6E, 0x65, 0x78, 0x74)
    cmp dword [rsi], 0x7478656E
    jne .check_stop
    add rsi, 4
    xor r14d, 1             ; Mod-2 wrap: 0 -> 1 -> 0 -> 1
    jmp .parse_loop

.check_stop:
    ; Check "stop" (0x73, 0x74, 0x6F, 0x70)
    cmp dword [rsi], 0x706F7473
    jne .syntax_err
    add rsi, 4

    ; Shift state bit into current_byte (MSB first)
    shl bl, 1
    or bl, r14b
    xor r14d, r14d          ; Reset state = 0
    inc r15d

    cmp r15d, 8
    jl .parse_loop

    ; Complete 8-bit byte collected in bl -> transform
    mov al, bl

    ; 1. Odd-byte inversion
    test r12, 1
    jz .skip_invert
    not al
.skip_invert:

    ; 2. Rolling bit-shift: rol al, (char_index % 8)
    mov ecx, r12d
    and ecx, 7
    rol al, cl

    ; 3. Chained XOR with previous decoded byte
    xor al, r13b
    mov r13b, al            ; prev_byte = decoded_byte

    ; Store decoded ASCII byte
    mov [rdi + r12], al
    inc r12

    ; Reset bit accumulators
    xor ebx, ebx
    xor r15d, r15d
    jmp .parse_loop

.eof_check:
    ; Must end cleanly on a byte boundary (0 leftover bits) and non-empty
    test r15d, r15d
    jnz .syntax_err
    test r12, r12
    jz .syntax_err

    mov byte [rdi + r12], 0
    mov rax, r12
    jmp .done

.syntax_err:
    mov rax, -1

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret
