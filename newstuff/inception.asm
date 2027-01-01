; StopNext (.sn) - Recursive Multi-Layer Execution (newstuff/inception.asm)
; Detects if VM output is valid .sn code, feeds it back into the decoder, and reports decode count.
default rel

extern in_buf
extern out_buf
extern bytes_io
extern GetStdHandle
extern WriteFile

global check_next_layer
global print_decode_count

section .bss
    msg_buf     resb 64

section .data
    prefix_msg  db 13, 10, "Decoded "
    prefix_len  equ $ - prefix_msg

    suffix_msg  db " times.", 13, 10
    suffix_len  equ $ - suffix_msg

section .text

; Checks if out_buf (length in rax) is valid, non-empty .sn code (multiple of 8 bits).
; If valid: copies stripped .sn bytes into in_buf and returns byte length in rax.
; If normal output: returns rax = 0.
check_next_layer:
    push rbx
    push rsi
    push rdi

    lea rsi, [out_buf]

    ; Strip trailing \r (13) and \n (10) added by print()
.strip_nl:
    test rax, rax
    jz .not_sn
    mov cl, [rsi + rax - 1]
    cmp cl, 10
    je .dec_len
    cmp cl, 13
    je .dec_len
    jmp .chk_mod4
.dec_len:
    dec rax
    jmp .strip_nl

.chk_mod4:
    test rax, rax
    jz .not_sn
    test rax, 3                 ; Must be an exact multiple of 4 bytes ("next" / "stop")
    jnz .not_sn

    xor rcx, rcx                ; rcx = byte offset
    xor rdx, rdx                ; rdx = "stop" token counter (total bits)

.scan_tokens:
    cmp rcx, rax
    jge .scan_done

    mov ebx, dword [rsi + rcx]
    cmp ebx, 0x7478656E         ; "next"
    je .next_tok
    cmp ebx, 0x706F7473         ; "stop"
    jne .not_sn

    inc rdx                     ; Each "stop" emits 1 bit
.next_tok:
    add rcx, 4
    jmp .scan_tokens

.scan_done:
    test rdx, rdx               ; Must contain at least 1 byte (8 bits)
    jz .not_sn
    test rdx, 7                 ; Total bits must be divisible by 8
    jnz .not_sn

    ; Valid .sn layer! Copy rax bytes from out_buf -> in_buf
    mov rcx, rax
    lea rdi, [in_buf]
    rep movsb

    pop rdi
    pop rsi
    pop rbx
    ret

.not_sn:
    xor eax, eax
    pop rdi
    pop rsi
    pop rbx
    ret

; Input: ecx = total decode count. Prints "Decoded N times." if ecx >= 2.
print_decode_count:
    cmp ecx, 2
    jl .skip_print

    push rbx
    push rsi
    push rdi
    sub rsp, 40                 ; 32 shadow + 8 alignment (3 pushes = 16-byte aligned)

    mov r8d, ecx                ; Save decode_count in r8d
    lea rdi, [msg_buf]

    ; Copy "\r\nDecoded "
    lea rsi, [prefix_msg]
    mov ecx, prefix_len
    rep movsb

    ; Convert r8d to decimal ASCII
    mov eax, r8d
    lea rbx, [rsp + 31]         ; Temp stack scratch area inside shadow space
    mov ecx, 10
.div_loop:
    xor edx, edx
    div ecx
    add dl, '0'
    mov [rbx], dl
    dec rbx
    test eax, eax
    jnz .div_loop

.copy_num:
    inc rbx
    lea rcx, [rsp + 32]
    cmp rbx, rcx
    jge .add_suffix
    mov al, [rbx]
    stosb
    jmp .copy_num

.add_suffix:
    lea rsi, [suffix_msg]
    mov ecx, suffix_len
    rep movsb

    ; Calculate total message length
    lea rax, [msg_buf]
    sub rdi, rax
    mov r8d, edi

    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [msg_buf]
    lea r9, [bytes_io]
    mov qword [rsp + 32], 0
    call WriteFile

    add rsp, 40
    pop rdi
    pop rsi
    pop rbx

.skip_print:
    ret
