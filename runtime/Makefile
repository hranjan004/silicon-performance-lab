CXX ?= c++
CPPFLAGS += -Iinclude
CXXFLAGS ?= -O2 -g
CXXFLAGS += -std=c++17 -Wall -Wextra -Wpedantic -Werror -pthread
SOURCES = src/runtime.cpp src/serial.cpp
.PHONY: all test clean sanitize
all: build/spl-runtime
build:
	mkdir -p build
build/spl-runtime: $(SOURCES) src/main.cpp include/runtime.hpp | build
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(SOURCES) src/main.cpp -o $@
build/runtime-tests: $(SOURCES) tests/runtime_test.cpp include/runtime.hpp | build
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(SOURCES) tests/runtime_test.cpp -o $@
test: all build/runtime-tests
	./build/runtime-tests
	python3 tests/serial_test.py
sanitize:
	$(MAKE) clean
	$(MAKE) test CXXFLAGS='-std=c++17 -O1 -g -Wall -Wextra -Wpedantic -Werror -pthread -fsanitize=address,undefined -fno-omit-frame-pointer'
clean:
	rm -rf build
