SERVER := server
SRC    := server.s
HOST   ?= 127.0.0.1
PORT   ?= 8080

$(SERVER): $(SRC)
	clang -arch arm64 -o $@ $<

run: $(SERVER)
	./$(SERVER)

test:
	@curl -sS -i 'http://$(HOST):$(PORT)/hello?name=world' -H 'X-Demo: 1'

clean:
	rm -f $(SERVER) *.o

.PHONY: run test clean
