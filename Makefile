ARMA3_TOOLS ?= $(HOME)/.local/share/Steam/steamapps/common/Arma 3 Tools
NASM ?= nasm
PYTHON ?= python3

BUILD := build
TOOLS := $(BUILD)/arma3tools
BINARIZE := $(TOOLS)/Binarize
ORIGINAL := $(ARMA3_TOOLS)/Binarize/binarize_x64.exe

.PHONY: all mirror clean

all: $(BINARIZE)/binarize_x64.exe mirror

$(BUILD)/binarize_patch.bin: $(wildcard src/*.asm)
	@mkdir -p $(BUILD)
	$(NASM) -f bin -i src/ -l $(BUILD)/binarize_patch.lst -o $@ src/binarize_patch.asm

$(BINARIZE)/binarize_x64.exe: $(BUILD)/binarize_patch.bin tools/patch_pe.py
	@mkdir -p $(BINARIZE)
	$(PYTHON) tools/patch_pe.py "$(ORIGINAL)" $< $@

mirror:
	@mkdir -p $(BINARIZE)
	@for entry in "$(ARMA3_TOOLS)"/*; do \
		name=$$(basename "$$entry"); \
		[ "$$name" = Binarize ] || ln -sfn "$$entry" "$(TOOLS)/$$name"; \
	done
	@for entry in "$(ARMA3_TOOLS)"/Binarize/*; do \
		name=$$(basename "$$entry"); \
		[ "$$name" = binarize_x64.exe ] || ln -sfn "$$entry" "$(BINARIZE)/$$name"; \
	done

clean:
	rm -rf $(BUILD)
