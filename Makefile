LUA ?= luajit
LUAROCKS ?= luarocks
LUAROCKS_FLAGS ?=

.PHONY: test-deps test integration

test-deps:
	$(LUAROCKS) --lua-version=5.1 $(LUAROCKS_FLAGS) --tree .test-deps install luaunit 3.5-1

test:
	$(LUA) tests/dashboard.lua

integration:
	python3 tests/test_live.py -v
