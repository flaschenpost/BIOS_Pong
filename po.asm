org 0x7C00
bits 16

%define COM1 0x3F8
%define STEP 1
%define WIDTH 4
%define HEIGHT 16
%define BSIZE 5

%define K_RSHIFT 1
%define K_LSHIFT 2
%define K_CTRL 4
%define K_ALT 8

struc Rect
    .x:     resw 1
    .y:     resw 1
    .sizex: resb 1
    .sizey: resb 1
    .xmin:  resw 1
    .ymin:  resw 1
    .xmax:  resw 1
    .ymax:  resw 1
endstruc

struc Move
    .none: resw 1
    .plus: resw 1
    .minus: resw 1
endstruc

%define MOVE_NONE Move.none
%define MOVE_PLUS Move.plus
%define MOVE_MINUS Move.minus

start:
    ; call serial_init
    jmp 0x0000:.go          ; normalisiert CS (falls das BIOS 07C0:0000 nutzt)
.go:


    cli
    ; Alten INT 08h Handler sichern (liegt an 0000:0020h)
    xor  ax, ax
    mov  es, ax
    mov  ax, [es:0x08*4]
    mov  [old_int08], ax
    mov  ax, [es:0x08*4 + 2]
    mov  [old_int08 + 2], ax

    ; Neuen Handler eintragen
    mov  word [es:0x08*4], pit_isr
    mov  [es:0x08*4 + 2], cs

    ; PIT Kanal 0 auf Mode 2 (Rate Generator / Periodisch), Low/High Byte
    mov  al, 00110100b          ; Kanal 0, Access lo/hi, Mode 2, Binary
    out  0x43, al
    mov  ax, 11932              ; 1193182 / 50 Hz = 10 ms
    out  0x40, al               ; Low-Byte
    mov  al, ah
    out  0x40, al               ; High-Byte

    mov ax, 0x0013      ; Grafikmodus 13h
    int 0x10

    mov ax, 0xA000
    mov es, ax

    xor ax, ax
    mov ds, ax
    mov ss, ax
    mov sp, 0x7C00          ; Stack wächst nach unten
    sti
    cld

    mov byte [p1dir], Move.none
    mov byte [p2dir], Move.none
    mov byte [ballx], Move.plus
    mov byte [bally], Move.minus

    mov word [action + Move.none], .nooperation
    mov word [action + Move.plus], .plus
    mov word [action + Move.minus], .minus

    cld                         ; Clear direction flag (increment DI forward)
    xor al, al                  ; AL = 0 (the byte value to write)
    mov di, playerA         ; Destination offset in ES:DI
    mov cx, Rect_size       ; Number of bytes to fill
    shl cx,1
    rep stosb                   ; Write AL to [ES:DI] CX times

    ; mov word [playerA + Rect.x], 0
    ; mov word [playerA + Rect.y], 0
    mov byte [playerA + Rect.sizex], WIDTH
    ;mov byte [playerA + Rect.sizey], HEIGHT
    mov byte [playerA + Rect.sizey], 200
    ;mov word [playerA + Rect.xmin], STEP
    mov word [playerA + Rect.ymin], STEP
    ; mov word [playerA + Rect.xmax], 0
    mov word [playerA + Rect.ymax], 2
    ;mov word [playerA + Rect.ymax], 200-HEIGHT

    mov word [playerB + Rect.x], 320-WIDTH
    mov word [playerB + Rect.y], 30
    mov byte [playerB + Rect.sizex], WIDTH
    mov byte [playerB + Rect.sizey], HEIGHT
    ;mov word [playerB + Rect.xmin], 320-WIDTH
    mov word [playerB + Rect.ymin], STEP
    ;mov word [playerB + Rect.xmax], 320-WIDTH
    mov word [playerB + Rect.ymax], 201-HEIGHT

    mov word [ball + Rect.x], 260
    mov word [ball + Rect.y], 50
    mov byte [ball + Rect.sizex], BSIZE
    mov byte [ball + Rect.sizey], BSIZE
    mov word [ball + Rect.xmin], WIDTH + STEP
    mov word [ball + Rect.ymin], STEP
    mov word [ball + Rect.xmax], 320-WIDTH-BSIZE+1
    mov word [ball + Rect.ymax], 200-BSIZE

    mov ax, [ticks_20ms]

    mov bx, playerA
    mov al, 4
    call .plot

    mov bx, playerB
    mov al, 9
    call .plot
.play:
    hlt                         ; CPU schläft stromsparend bis zum nächsten Interrupt
    cmp  ax, [ticks_20ms]
    jae   .play                  ; Falls ein anderer IRQ (z.B. Tastatur) geweckt hat, weiter warten
    inc ax
    push ax

    mov ah, 0x02
    int 16h
    mov cl, al

    mov byte [p2dir], 0

    mov bl, K_RSHIFT
    test cl, bl
    jz .nobrshift
    mov byte [p2dir], 1
.nobrshift:

    mov bl, K_CTRL
    test cl, bl
    jz .noctrl
    mov byte [p2dir], 2
.noctrl:

    ; player 2 movement? 
    mov byte al, [p2dir]
    test al, al
    ; no movement
    jz .nop2
    
    ; clear position
    mov bx, playerB
    mov al, 0
    call .plot

    mov bx, playerB
    add bx, 2
    ; up or down?
    mov byte al, [p2dir]
    cmp al, 1
    jne .p2down
    
    ; up
    mov bx, playerB
    add bx, 2
    call .minus
    jmp .replotB

    ; down
.p2down:
    call .plus
    jmp .replotB

.replotB:
    mov bx, playerB
    mov al, 9
    call .plot
.nop2:

    ;mov bx, playerA
    ;mov al, 4
    ;call .plot

    mov bx, ball
    mov al, 0
    call .plot

    movzx bx, byte [ballx]
    and bx, 7
    mov ax, [action + bx]
    mov bx, ball
    call ax
    test ax,ax
    jz .noborderx
    ; todo Randcheck
    mov byte [ballx], al

.noborderx:
    movzx bx, byte [bally]
    and bx, 7
    mov ax, [action + bx]
    mov bx, ball
    add bx, 2
    call ax
    test ax,ax
    jz .nobordery
    mov  byte[bally], al
.nobordery:

    mov bx, ball
    mov al, 14
    call .plot

    pop ax
    jmp .play

.theend:
    hlt
    jmp .theend

.plot:
    imul di, [bx + Rect.y], 320
    add di, [bx + Rect.x]
    mov dl, byte [bx + Rect.sizey]
    movzx bx, byte [bx + Rect.sizex]
.ploop:
    mov cx, bx
    rep stosb
    add di, 320
    sub di, bx
    dec dl
    jnz .ploop
    ret

.nooperation:
    xor ax, ax
    ret
; bx: rect
.plus: 
    mov ax, [bx + Rect.x]
    add ax, STEP
    cmp ax, [bx + Rect.xmax]
    jge .switchminus
    ; sub ax, STEP
    mov [bx + Rect.x], ax
    mov ax, MOVE_NONE
    ret
.switchminus:
    mov ax, MOVE_MINUS
    ret

.minus: 
    mov ax, [bx + Rect.x]
    cmp ax, [bx + Rect.xmin]
    jb .switchplus
    sub ax, STEP
    mov [bx + Rect.x], ax
    mov ax, MOVE_NONE
    ret
.switchplus:
    mov ax, MOVE_PLUS
    ret

; --- 2. Interrupt Service Routine (wird alle 20 ms aufgerufen) ---
pit_isr:
    inc  word [ticks_20ms]      ; Unser eigener 20ms-Zähler (driftfrei!)
    
    ; WICHTIG: EOI (End of Interrupt) an PIC senden, sonst kommt kein weiterer IRQ!
    push ax
    mov  al, 0x20
    out  0x20, al
    pop  ax
    iret

; %include "serial.inc"
poweroff:

mov dx, 0x604
mov ax, 0x2000
out dx, ax          ; QEMU (neuere Versionen, PIIX4/Q35 ACPI)

; plot: BX = Zeiger auf Rect, ES = 0xA000
; zerstört AX, CX, DI
    

times 510-($-$$) db 0
dw 0xAA55

absolute 0x7E00             ; nur Adressen, keine Bytes im Image
playerA : resb Rect_size
playerB : resb Rect_size
ball    : resb Rect_size 
action  : resb Move_size
key     : resw 1
ticks_20ms : resw 1
old_int08 :  resw 1
ballx : resb 1
bally : resb 1
p1dir : resb 1
p2dir : resb 1
