# Simple, bare metal legacy X86-16 BIOS assembly pong

Inspired by https://www.youtube.com/watch?v=rHSFskqvgsA, usable with old laptop

## assembly

nasm -f bin po.asm -o boot.bin

## Run in qemu

qemu-system-i386 -drive format=raw,file=boot.bin -serial stdio

## Run on old PC/Laptop

*CAREFUL* This kills all filesystems and (usable) data on the stick sdX

dd if=boot.bin of=/dev/sdX bs=512 && sync

