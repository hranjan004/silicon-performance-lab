CXX ?= c++
CXXFLAGS ?= -std=c++17 -O2 -g -Wall -Wextra -Wpedantic -Werror -pthread
BUILD = ../build/v2
.PHONY: all test rtl uart build-fpga sanitize
all: $(BUILD)/spl-v2 $(BUILD)/runtime-tests
$(BUILD):
	mkdir -p $@
$(BUILD)/spl-v2: runtime.cpp runtime.hpp main.cpp | $(BUILD)
	$(CXX) $(CXXFLAGS) runtime.cpp main.cpp -o $@
$(BUILD)/runtime-tests: runtime.cpp runtime.hpp tests/runtime_test.cpp | $(BUILD)
	$(CXX) $(CXXFLAGS) runtime.cpp tests/runtime_test.cpp -o $@
test: all rtl
	python3 tests/transport_test.py
rtl:
	sh test.sh
uart:
	python3 benchmark_uart.py
build-fpga:
	python3 build.py
sanitize:
	$(MAKE) -B all CXXFLAGS='-std=c++17 -O1 -g -Wall -Wextra -Wpedantic -Werror -pthread -fsanitize=address,undefined -fno-omit-frame-pointer'
	python3 tests/transport_test.py
mapped:
	python3 test_mapped.py
