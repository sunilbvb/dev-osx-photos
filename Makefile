.PHONY: start stop restart dev desktop build build-macos status logs test audit

start:
	./scripts/dev_osx_photos.sh start

stop:
	./scripts/dev_osx_photos.sh stop

restart:
	./scripts/dev_osx_photos.sh restart

dev:
	./scripts/dev_osx_photos.sh dev

desktop:
	./scripts/dev_osx_photos.sh desktop

build:
	./scripts/dev_osx_photos.sh build

build-macos:
	./scripts/dev_osx_photos.sh build-macos

status:
	./scripts/dev_osx_photos.sh status

logs:
	./scripts/dev_osx_photos.sh logs

audit:
	cd backend && uv run backend --audit --mode auto

test:
	cd backend && PYTHONPATH=src .venv/bin/python -m unittest discover -s tests -v
	cd frontend && flutter analyze && flutter test
