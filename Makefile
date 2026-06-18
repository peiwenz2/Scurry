.PHONY: build run clean install

build:
	./build.sh

run: build
	open ./Scurry.app

clean:
	rm -rf Scurry.app .build assets

# Copy into /Applications and launch.
install: build
	rm -rf /Applications/Scurry.app
	cp -R ./Scurry.app /Applications/
	open /Applications/Scurry.app
