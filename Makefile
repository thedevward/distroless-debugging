SHELL := /bin/sh
.DEFAULT_GOAL := help

# Image names and tags
APP_NAME ?= lab-python
LEGACY_IMAGE ?= python:3.12-slim
BROKEN_IMAGE ?= $(APP_NAME)-broken:latest
DEV_IMAGE ?= $(APP_NAME):latest-dev
PROD_IMAGE ?= $(APP_NAME):latest
SIDECAR_IMAGE ?= cgr.dev/chainguard/busybox:latest

# BuildKit builder command for local image loading
BUILDX := docker buildx build --load

# Host port mapping
PORT ?= 8080

.PHONY: help build-broken build-dev build-prod build-all scan break debug-sidecar fix-prod clean

help:
	@echo "Available targets:"
	@echo "  make scan          - Scan legacy baseline vs. Chainguard images with Grype"
	@echo "  make break         - Build and run broken distroless container (fails at runtime)"
	@echo "  make debug-sidecar - Run an ephemeral sidecar attached to the container network/PIDs"
	@echo "  make fix-prod      - Build and run the fixed distroless production image"
	@echo "  make clean         - Remove built lab images and stop lingering lab containers"

build-broken:
	$(BUILDX) -t $(BROKEN_IMAGE) -f 02-distroless-broken/Dockerfile .

build-dev:
	$(BUILDX) -t $(DEV_IMAGE) -f 03-debugging/Dockerfile.dev .

build-prod:
	$(BUILDX) -t $(PROD_IMAGE) -f 03-debugging/Dockerfile.prod .

build-all: build-broken build-dev build-prod

scan: build-prod
	@echo " "
	@echo " "
	@echo "Scanning legacy baseline image ($(LEGACY_IMAGE)) ..."
	@echo " "
	@echo " "
	-grype $(LEGACY_IMAGE) --only-fixed
	@echo " "
	@echo " "
	@echo " "
	@echo "Scanning Chainguard production image ($(PROD_IMAGE)) ..."
	@echo " "
	@echo " "
	-grype $(PROD_IMAGE) --only-fixed

# Starts container, lets app.py start and fail immediately without failing make itself
break: build-broken
	-docker run --rm -p $(PORT):8080 $(BROKEN_IMAGE)

# Starts a temporary container in background (or attaches a debug sidecar)
debug-sidecar: build-dev
	@docker rm -f $(APP_NAME)-dev 2>/dev/null || true
	@docker run -d --rm --entrypoint "" -p $(PORT):8080 --name $(APP_NAME)-dev $(DEV_IMAGE) sleep 300
	@trap 'docker rm -f $(APP_NAME)-dev >/dev/null 2>&1 || true' EXIT; \
		docker run --rm -it \
			--pid=container:$(APP_NAME)-dev \
			--net=container:$(APP_NAME)-dev \
			$(SIDECAR_IMAGE) sh

fix-prod: build-prod
	docker run --rm -p $(PORT):8080 $(PROD_IMAGE)

clean:
	-docker rm -f $(APP_NAME)-dev 2>/dev/null || true
	-docker rmi $(BROKEN_IMAGE) $(DEV_IMAGE) $(PROD_IMAGE) 2>/dev/null || true
