ARMA3_TOOLS ?= $(HOME)/.local/share/Steam/steamapps/common/Arma 3 Tools
NASM ?= nasm
PYTHON ?= python3

BUILD := build
TOOLS := $(BUILD)/arma3tools
BINARIZE := $(TOOLS)/Binarize
ORIGINAL := $(ARMA3_TOOLS)/Binarize/binarize_x64.exe
SHARED := bin binarize.exe PhysX_64.dll PhysXCommon_64.dll PhysXCooking_64.dll PhysXFoundation_64.dll PhysXGpu_64.dll steam_api64.dll

.PHONY: all clean

all: $(BINARIZE)/binarize_x64.exe $(addprefix $(BINARIZE)/,$(SHARED))

$(BUILD)/vertex_index.bin: src/vertex_index.asm
	@mkdir -p $(BUILD)
	$(NASM) -f bin -l $(BUILD)/vertex_index.lst -o $@ $<

$(BINARIZE)/binarize_x64.exe: $(BUILD)/vertex_index.bin tools/patch_pe.py
	@mkdir -p $(BINARIZE)
	$(PYTHON) tools/patch_pe.py "$(ORIGINAL)" $< $@

$(addprefix $(BINARIZE)/,$(SHARED)):
	@mkdir -p $(BINARIZE)
	ln -sfn "$(ARMA3_TOOLS)/Binarize/$(notdir $@)" "$@"

clean:
	rm -rf $(BUILD)
