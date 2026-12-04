/* 64 KiB RAM at 0x0. Code starts at 0 (reset PC). Stack grows down from the top. */
OUTPUT_ARCH("riscv")
ENTRY(_start)
SECTIONS
{
  . = 0x0;
  .text.init : { *(.text.init) }
  .text      : { *(.text*) }
  .rodata    : { *(.rodata*) *(.srodata*) }
  .data      : { *(.data*) *(.sdata*) }
  __bss_start = .;
  .bss       : { *(.bss*) *(.sbss*) *(COMMON) }
  _end = .;
  __stack_top = 0x10000;
}
