# lsqlite3 0.9.6

`lsqlite3.c` from the [upstream v0.9.6 release](https://lua.sqlite.org/home/zip/lsqlite3_v096.zip?uuid=v0.9.6).
The MIT license is included in the source file. Only trailing whitespace was
removed. SHA-256 of the original upstream file:
`a3de0d56dcdd7df85e334174cd46e70451f996bc843e735ab1d8a8e8804f9486`.

The Linux cross-build links it into MQ2Lua with the existing vcpkg SQLite and
LuaJIT libraries so Lua scripts can `require('lsqlite3')` without LuaRocks.
