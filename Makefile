ASM = nasm
ASMFLAGS = -f elf64
LD = ld
TARGET = stopnext

all: $(TARGET)

$(TARGET): interpreter.o
	$(LD) interpreter.o -o $(TARGET)

interpreter.o: interpreter.asm
	$(ASM) $(ASMFLAGS) interpreter.asm -o interpreter.o

test: $(TARGET)
	./$(TARGET) hello.sn

clean:
	rm -f interpreter.o $(TARGET)
