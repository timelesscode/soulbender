#!/bin/bash
g++ main.cpp -o main -I/home/gamedev/raylib/src -L/home/gamedev/raylib/src -lraylib -lm
gcc -std=c11 -Wall spiritbound.c -o spiritbound -I/home/gamedev/raylib/src -L/home/gamedev/raylib/src -lraylib -lGL -lm -lpthread -ldl -lrt -lX11
odin build .