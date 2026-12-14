# Out-of-tree build for wscanfd.
#   make                 build against the running kernel's headers
#   make CC=gcc-11       build with a specific compiler
#   make KVER=<release>  build for another installed kernel
obj-m := wscanfd.o

KVER ?= $(shell uname -r)
KDIR ?= /lib/modules/$(KVER)/build

all:
	$(MAKE) -C $(KDIR) M=$(CURDIR) modules

clean:
	$(MAKE) -C $(KDIR) M=$(CURDIR) clean
