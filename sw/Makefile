.PHONY: all open build clean

all: 
	@echo "Valid make targets are:"
	@echo " build     - to create the project"
	@echo " open      - to open the created project"
	@echo " clean     - to delete the project files (src/ is kept)"

open:
	vitis -workspace ./project_sw &

build:
	xsct tcl/sdk.tcl
	cp -f project_sw/sw_design/src/lscript.ld src/.
	cp -f project_sw/sw_design/src/Xilinx.spec src/.
	rm -rf project_sw/sw_design/src
	ln -s ../../src/ project_sw/sw_design/src
		
clean:
	rm -rf vitis.* vitis* .Xil/ webtalk* project_sw *.log
