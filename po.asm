org 0x7C00
bits 16

%define COM1 0x3F8
%define STEP 1
%define WIDTH 6
%define HEIGHT 25
%define BSIZE 5
%define BGCOL 0xC5
%define PACOL 4
%define PBCOL 9
%define BACOL 0xC5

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
    jmp 0x0000:.go          ; normalisiert CS (falls das BIOS 07C0:0000 nutzt)
.go:

    call hellostart

    cli
    ;; 70 Hertz
    mov al, 0x36            ; Kanal 0, Low/High-Byte, Modus 3
    out 0x43, al
    mov ax, 0x4295
    shr ax, 1
    out 0x40, al
    mov al, ah
    out 0x40, al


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

    mov bx, disk_dap
    mov byte [bx], 10h
    mov byte [bx+1], 0
    mov word [bx+2], 0x3
    mov word [bx+4], 0x7E00
    mov word [bx+6], 0x0000
    mov dword [bx+8], 0x00000001
    mov word [bx+12], 0x0000
    mov word [bx+14], 0x0000
    mov si, bx
    mov ah, 42h
    int 13h

    call sound_off
    mov byte [snd], 0
    call serial_init
    mov al, 'Y'
    call serial_putc
    call theProgram

hellostart:
    push bx
    mov ah, 0x0E    ; Funktion 0x0E: Zeichen im Teletype-Modus ausgeben
    mov al, ' '     ; Auszugebendes ASCII-Zeichen
    int 0x10        ; Video-BIOS-Interrupt auslösen
    mov ah, 0x0E    ; Funktion 0x0E: Zeichen im Teletype-Modus ausgeben
    mov al, 'H'     ; Auszugebendes ASCII-Zeichen
    int 0x10        ; Video-BIOS-Interrupt auslösen
    mov ah, 0x0E    ; Funktion 0x0E: Zeichen im Teletype-Modus ausgeben
    mov al, 'I'     ; Auszugebendes ASCII-Zeichen
    int 0x10        ; Video-BIOS-Interrupt auslösen

    mov ah, 0x00    ; Funktion 0x00: Auf Tastendruck warten (blockierend)
    int 0x16        ; Tastatur-BIOS-Interrupt auslösen
    pop bx
    ret
times 510-($-$$) db 0
dw 0xAA55

theProgram:

    mov byte [p1dir], Move.none
    mov byte [p2dir], Move.none
    mov byte [ballx], Move.plus
    mov byte [bally], Move.minus

    mov word [action + Move.none], .nooperation
    mov word [action + Move.plus], plus
    mov word [action + Move.minus], minus

    cld                         ; Clear direction flag (increment DI forward)
    xor al, al                  ; AL = 0 (the byte value to write)
    mov di, playerA         ; Destination offset in ES:DI
    mov cx, Rect_size       ; Number of bytes to fill
    shl cx,1
    rep stosb                   ; Write AL to [ES:DI] CX times

    ; mov word [playerA + Rect.x], 0
    mov word [playerA + Rect.y], 8
    mov byte [playerA + Rect.sizex], WIDTH
    ;mov byte [playerA + Rect.sizey], HEIGHT
    mov byte [playerA + Rect.sizey], 200-8
    ;mov word [playerA + Rect.xmin], STEP
    mov word [playerA + Rect.ymin], 8+STEP
    ; mov word [playerA + Rect.xmax], 0
    mov word [playerA + Rect.ymax], 2
    ;mov word [playerA + Rect.ymax], 200-HEIGHT

    mov word [playerB + Rect.x], 320-WIDTH
    mov word [playerB + Rect.y], 30
    mov byte [playerB + Rect.sizex], WIDTH
    mov byte [playerB + Rect.sizey], HEIGHT
    ;mov word [playerB + Rect.xmin], 320-WIDTH
    mov word [playerB + Rect.ymin], 8+STEP
    ;mov word [playerB + Rect.xmax], 320-WIDTH
    mov word [playerB + Rect.ymax], 201-HEIGHT

    mov word [ball + Rect.x], 160
    mov word [ball + Rect.y], 50
    mov byte [ball + Rect.sizex], BSIZE
    mov byte [ball + Rect.sizey], BSIZE
    mov word [ball + Rect.xmin], WIDTH + STEP
    mov word [ball + Rect.ymin], 8+STEP
    mov word [ball + Rect.xmax], 320-WIDTH-BSIZE+1
    mov word [ball + Rect.ymax], 200-BSIZE

    mov cx, 0xFFFF
    mov al, BGCOL

    mov di, 8*320
    sub cx, di

    rep stosb

    mov bx, playerA
    mov al, PACOL
    call plot

    mov bx, playerB
    mov al, PBCOL
    call plot

    ; ax muss auf dem zuletzt bearbeiteten tick stehen
.play:
    mov ax, [0x046C]
.tick:  
    hlt
    cmp ax, [0x046C]
    je .tick                 ; CPU schläft stromsparend bis zum nächsten Interrupt

    mov al, [snd]
    test al,al
    jz .noopsnd
    dec al
    mov [snd], al
    jnz .noopsnd
    call sound_off

    .noopsnd:

    mov al, [rstart]
    test al, al
    jz .nooprstart
    dec al
    mov [rstart], al
    jnz .norstart
    
    mov bx, ball
    mov al, BGCOL
    call plot

    in al, 0x40

    mov byte [ballx], Move.minus
    test al, 4
    jz .rstartright
    mov byte [ballx], Move.plus
    .rstartright:
    mov ah, 200
    mul ah
    mov al, ah
    xor ah, ah
    mov bx, ball
    mov word [bx + Rect.y], ax
    mov word [bx + Rect.x], 160
    mov al, 14

    .norstart:
    mov bx, ball
    call plot
    
    jmp .play

    .nooprstart:
    call read_keys

    call move_players

    call move_ball

    test al, al
    jz .nocheck
    ; 2 = left clash
    cmp al, 2
    je .leftcheck

    ; 4 = right clash
    mov ax, [playerB+Rect.y]
    mov bx, [ball + Rect.y]

    add ax, HEIGHT
    cmp bx, ax
    jae .clash1
    sub ax, HEIGHT

    add bx, BSIZE
    cmp ax, bx
    jae .clash2
    jmp .noclash

  .clash1:
    inc byte [lostB]
    mov byte [snd], 5
    mov byte [rstart], 175
    ;mov ax, 0x1530
    mov ax, 0x5D6
    call sound_on
    jmp .showpoints

  .clash2:
    inc byte [lostB]
    mov byte [snd], 5
    mov byte [rstart], 175
    ;mov ax, 0x1530
    mov ax, 0x5D6
    call sound_on
    jmp .showpoints

    jmp .noclash

    .leftcheck:
    jmp .noclash

    .showpoints:
    mov ah, 0x02            ; Funktion: Set Cursor Position
    xor bh, bh              ; Videoseite 0
    xor dh, dh              ; DH = Zeile 0
    mov dl, 22              ; DL = Spalte 30
    int 0x10 

    mov bl, 47
    mov byte cl, [lostB]
    call pointplot
    call pointplot
    call pointplot
    call pointplot
    call pointplot
    call pointplot
    call pointplot
    call pointplot
    jmp .nocheck

  .noclash:
    mov ax, 0x0A98
    mov byte [snd], 3
    call sound_on
  .nocheck:
    ; Punkte Darstellen;
    ; 1. Cursor auf Zeile 0, Spalte 30 setzen

    jmp .play

.theend:
    hlt
    jmp .theend

.poweroff:

mov dx, 0x604
mov ax, 0x2000
out dx, ax          ; QEMU (neuere Versionen, PIIX4/Q35 ACPI)

.nooperation:
    xor ax, ax
    ret

pointplot:
    mov ah, 0x0E
    mov al, '0'
    shl cl, 1
    jnc .draw
    mov al, 'I'
    .draw:
    int 0x10
    ret

; plot: BX = Zeiger auf Rect, ES = 0xA000
; zerstört AX, CX, DI
plot:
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

; bx: rect
plus: 
    mov ax, [bx + Rect.x]
    add ax, STEP
    cmp ax, [bx + Rect.xmax]
    jge .switch
    ; sub ax, STEP
    mov [bx + Rect.x], ax
    mov ax, MOVE_NONE
    ret
.switch:
    mov ax, MOVE_MINUS
    ret

minus: 
    mov ax, [bx + Rect.x]
    cmp ax, [bx + Rect.xmin]
    jb .switch
    sub ax, STEP
    mov [bx + Rect.x], ax
    mov ax, MOVE_NONE
    ret
.switch:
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
    
    ;; stores result in [p1dir] and [p2dir]
read_keys:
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
    ret

move_players:
    ; player 2 movement? 
    mov byte al, [p2dir]
    test al, al
    ; no movement
    jz .nop2
    
    ; clear position
    mov bx, playerB
    mov al, BGCOL
    call plot

    mov bx, playerB
    add bx, 2
    ; up or down?
    mov byte al, [p2dir]
    cmp al, 1
    jne .p2down
    
    ; up
    mov bx, playerB
    add bx, 2
    call minus
    call minus
    jmp .replotB

    ; down
  .p2down:
    call plus
    call plus
    jmp .replotB

  .replotB:
    mov bx, playerB
    mov al, PBCOL
    call plot
  .nop2:
  ret

move_ball:
    mov bx, ball
    mov al, BGCOL
    call plot

    movzx bx, byte [bally]
    and bx, 7
    mov ax, [action + bx]
    mov bx, ball
    add bx, 2
    call ax
    test ax,ax
    jz .nobordery
    mov byte [bally], al

  .nobordery:
    movzx bx, byte [ballx]
    and bx, 7
    mov ax, [action + bx]
    mov bx, ball
    call ax
    test ax,ax
    jz .noborderx
    mov  byte[ballx], al
  .noborderx:

    push ax
    mov bx, ball
    mov al, 14
    call plot
    pop ax
    ret

%include "serial.inc"
aythere:
    mov ah, 0x0E    ; Funktion 0x0E: Zeichen im Teletype-Modus ausgeben
    mov al, ' '     ; Auszugebendes ASCII-Zeichen
    int 0x10        ; Video-BIOS-Interrupt auslösen
    mov ah, 0x0E    ; Funktion 0x0E: Zeichen im Teletype-Modus ausgeben
    mov al, 'Y'     ; Auszugebendes ASCII-Zeichen
    int 0x10        ; Video-BIOS-Interrupt auslösen
    mov ah, 0x0E    ; Funktion 0x0E: Zeichen im Teletype-Modus ausgeben
    mov al, 'A'     ; Auszugebendes ASCII-Zeichen
    int 0x10        ; Video-BIOS-Interrupt auslösen
    mov ah, 0x00    ; Funktion 0x00: Auf Tastendruck warten (blockierend)
    int 0x16        ; Tastatur-BIOS-Interrupt auslösen
    ret

; Input: AX = Frequenz-Teiler (1193180 / gewünschte Frequenz in Hz)
; Beispiele:
;   ~440 Hz (A4, Wand-Treffer)  -> AX = 2712
;   ~880 Hz (A5, Schläger)      -> AX = 1356
;   ~220 Hz (A3, Punkt/Verlust) -> AX = 5424

sound_on:
    push ax
    mov al, 0xB6            ; PIT Kanal 2, LSB+MSB, Rechteckwelle (Mode 3)
    out 0x43, al
    out 0x80, al
    pop ax
    out 0x42, al            ; Low-Byte des Frequenz-Teilers senden
    out 0x80, al
    mov al, ah
    out 0x42, al            ; High-Byte des Frequenz-Teilers senden
    out 0x80, al

    in al, 0x61             ; Aktuellen Zustand von Port 61h lesen
    or al, 0x03             ; Bits 0 und 1 setzen (Timer 2 Gate + Speaker an)
    out 0x61, al
    ret

sound_off:
    in al, 0x61
    and al, 0xFC            ; Bits 0 und 1 löschen (Speaker aus)
    out 0x61, al
    ret

times 2048-($-$$) db 0
absolute 0x8400             ; nur Adressen, keine Bytes im Image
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
lostA : resb 1
lostB : resb 1
disk_dap : resb 16
snd : resb 1
rstart : resb 1
