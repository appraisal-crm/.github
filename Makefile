# ==============================================================================
# Appraisal CRM - Master Makefile
# ==============================================================================

# Locate project root directory dynamically (works whether run from root or .github/)
MAKEFILE_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
ifeq ($(notdir $(MAKEFILE_DIR)),.github)
  ROOT_DIR := $(abspath $(MAKEFILE_DIR)/..)
else
  ROOT_DIR := $(MAKEFILE_DIR)
endif

INFRA_DIR   := $(ROOT_DIR)/infra
REQ_DIR     := $(ROOT_DIR)/request-service
INSPECT_DIR := $(ROOT_DIR)/inspect-service
REVIEW_DIR  := $(ROOT_DIR)/review-service
NOTIF_DIR   := $(ROOT_DIR)/notification-service
FRONT_DIR   := $(ROOT_DIR)/frontend

COMPOSE := docker compose

# Colors
CYAN   := \033[36m
GREEN  := \033[32m
YELLOW := \033[33m
BLUE   := \033[34m
BOLD   := \033[1m
RESET  := \033[0m

.PHONY: help up start down stop restart clean \
        infra-up infra-down bootstrap-keycloak \
        backend-up backend-down backend-build \
        frontend-up frontend-down frontend-env frontend-install frontend-dev \
        db-up db-down migrate-up migrate-down \
        status ps health urls

# Default target
.DEFAULT_GOAL := help

help: ## Show this help message
	@echo ""
	@echo "$(BOLD)$(CYAN)Appraisal CRM - Available Commands$(RESET)"
	@echo ""
	@echo "$(BOLD)$(GREEN)=== Full Project Lifecycle ===$(RESET)"
	@echo "  $(CYAN)make up$(RESET) / $(CYAN)make start$(RESET)      Start EVERYTHING (Infra + Keycloak bootstrap + All Go services + Frontends)"
	@echo "  $(CYAN)make down$(RESET) / $(CYAN)make stop$(RESET)       Stop all services, frontends, and infrastructure containers"
	@echo "  $(CYAN)make restart$(RESET)                 Restart all services, frontends, and infrastructure"
	@echo "  $(CYAN)make clean$(RESET)                   Stop everything and purge all persistent volumes"
	@echo ""
	@echo "$(BOLD)$(GREEN)=== Infrastructure (Keycloak & Kafka) ===$(RESET)"
	@echo "  $(CYAN)make infra-up$(RESET)               Start Keycloak, Kafka, Kafka-UI, Keycloak Postgres"
	@echo "  $(CYAN)make infra-down$(RESET)             Stop shared infrastructure"
	@echo "  $(CYAN)make bootstrap-keycloak$(RESET)     Configure Keycloak realm, roles, client, and test users"
	@echo ""
	@echo "$(BOLD)$(GREEN)=== Go Microservices (Docker) ===$(RESET)"
	@echo "  $(CYAN)make backend-up$(RESET)              Build and start all 4 Go services in Docker"
	@echo "  $(CYAN)make backend-down$(RESET)            Stop all Go services"
	@echo "  $(CYAN)make backend-build$(RESET)           Rebuild Docker images for all backend services"
	@echo ""
	@echo "$(BOLD)$(GREEN)=== Frontend Apps (Docker) ===$(RESET)"
	@echo "  $(CYAN)make frontend-up$(RESET)             Build and start Client (:5173) and Office (:5174) in Docker"
	@echo "  $(CYAN)make frontend-down$(RESET)           Stop frontend containers"
	@echo "  $(CYAN)make frontend-env$(RESET)            Create .env files for client and office apps"
	@echo "  $(CYAN)make frontend-install$(RESET)        Install local frontend workspace dependencies (pnpm)"
	@echo "  $(CYAN)make frontend-dev$(RESET)            Start local frontend dev server (without Docker)"
	@echo ""
	@echo "$(BOLD)$(GREEN)=== Local Dev (Databases Only) ===$(RESET)"
	@echo "  $(CYAN)make db-up$(RESET)                   Start only DBs & Redis for local 'go run' development"
	@echo "  $(CYAN)make db-down$(RESET)                 Stop local development databases"
	@echo "  $(CYAN)make migrate-up$(RESET)              Run database migrations for all services"
	@echo ""
	@echo "$(BOLD)$(GREEN)=== Diagnostics & Status ===$(RESET)"
	@echo "  $(CYAN)make status$(RESET) / $(CYAN)make ps$(RESET)         List all running containers and health status"
	@echo "  $(CYAN)make health$(RESET)                  Check HTTP health of all services and frontend"
	@echo "  $(CYAN)make urls$(RESET)                    Display table of all access URLs and Swagger docs"
	@echo ""

# ------------------------------------------------------------------------------
# Full Lifecycle
# ------------------------------------------------------------------------------

up start: infra-up bootstrap-keycloak backend-up frontend-env frontend-up ## Start entire system
	@$(MAKE) -f "$(MAKEFILE_DIR)/Makefile" urls
	@echo "$(GREEN)$(BOLD)✓ Entire project is up and running!$(RESET)"

down stop: frontend-down backend-down infra-down ## Stop entire system
	@echo "$(YELLOW)✓ All services stopped.$(RESET)"

restart: down up ## Restart entire system

clean: ## Stop and remove all containers, networks, and volumes
	@echo "$(YELLOW)Purging all containers and volumes...$(RESET)"
	-$(COMPOSE) -f $(FRONT_DIR)/docker-compose.yml --project-directory $(FRONT_DIR) down -v --remove-orphans
	-$(COMPOSE) -f $(REQ_DIR)/docker-compose.yml --project-directory $(REQ_DIR) --profile app down -v --remove-orphans
	-$(COMPOSE) -f $(INSPECT_DIR)/docker-compose.yml --project-directory $(INSPECT_DIR) --profile app down -v --remove-orphans
	-$(COMPOSE) -f $(REVIEW_DIR)/docker-compose.yml --project-directory $(REVIEW_DIR) --profile app down -v --remove-orphans
	-$(COMPOSE) -f $(NOTIF_DIR)/docker-compose.yml --project-directory $(NOTIF_DIR) --profile app down -v --remove-orphans
	-$(COMPOSE) -f $(INFRA_DIR)/docker-compose.yml --project-directory $(INFRA_DIR) down -v --remove-orphans
	@echo "$(GREEN)✓ Cleanup complete.$(RESET)"

# ------------------------------------------------------------------------------
# Infrastructure
# ------------------------------------------------------------------------------

infra-up: ## Start shared infra
	@echo "$(CYAN)Starting shared infra (Keycloak, Kafka, Kafka UI)...$(RESET)"
	$(COMPOSE) -f $(INFRA_DIR)/docker-compose.yml --project-directory $(INFRA_DIR) up -d

infra-down: ## Stop shared infra
	@echo "$(CYAN)Stopping shared infra...$(RESET)"
	$(COMPOSE) -f $(INFRA_DIR)/docker-compose.yml --project-directory $(INFRA_DIR) down

bootstrap-keycloak: ## Bootstrap Keycloak realm, roles, client and users
	@echo "$(CYAN)Configuring Keycloak...$(RESET)"
	@bash $(INFRA_DIR)/scripts/bootstrap-keycloak.sh

# ------------------------------------------------------------------------------
# Backend Microservices
# ------------------------------------------------------------------------------

backend-up: ## Start all Go microservices in Docker
	@echo "$(CYAN)Starting request-service...$(RESET)"
	$(COMPOSE) -f $(REQ_DIR)/docker-compose.yml --project-directory $(REQ_DIR) --profile app up -d --build
	@echo "$(CYAN)Starting inspect-service...$(RESET)"
	$(COMPOSE) -f $(INSPECT_DIR)/docker-compose.yml --project-directory $(INSPECT_DIR) --profile app up -d --build
	@echo "$(CYAN)Starting review-service...$(RESET)"
	$(COMPOSE) -f $(REVIEW_DIR)/docker-compose.yml --project-directory $(REVIEW_DIR) --profile app up -d --build
	@echo "$(CYAN)Starting notification-service...$(RESET)"
	$(COMPOSE) -f $(NOTIF_DIR)/docker-compose.yml --project-directory $(NOTIF_DIR) --profile app up -d --build

backend-down: ## Stop all Go microservices
	@echo "$(CYAN)Stopping backend services...$(RESET)"
	-$(COMPOSE) -f $(REQ_DIR)/docker-compose.yml --project-directory $(REQ_DIR) --profile app down
	-$(COMPOSE) -f $(INSPECT_DIR)/docker-compose.yml --project-directory $(INSPECT_DIR) --profile app down
	-$(COMPOSE) -f $(REVIEW_DIR)/docker-compose.yml --project-directory $(REVIEW_DIR) --profile app down
	-$(COMPOSE) -f $(NOTIF_DIR)/docker-compose.yml --project-directory $(NOTIF_DIR) --profile app down

backend-build: ## Build Docker images for all services
	$(COMPOSE) -f $(REQ_DIR)/docker-compose.yml --project-directory $(REQ_DIR) build
	$(COMPOSE) -f $(INSPECT_DIR)/docker-compose.yml --project-directory $(INSPECT_DIR) build
	$(COMPOSE) -f $(REVIEW_DIR)/docker-compose.yml --project-directory $(REVIEW_DIR) build
	$(COMPOSE) -f $(NOTIF_DIR)/docker-compose.yml --project-directory $(NOTIF_DIR) build

# ------------------------------------------------------------------------------
# Frontend
# ------------------------------------------------------------------------------

frontend-env: ## Copy .env.example to .env for frontend apps if not exist
	@echo "$(CYAN)Setting up frontend environment files...$(RESET)"
	@if [ ! -f $(FRONT_DIR)/apps/client/.env ]; then \
		cp $(FRONT_DIR)/apps/client/.env.example $(FRONT_DIR)/apps/client/.env; \
		echo "  Created apps/client/.env"; \
	fi
	@if [ ! -f $(FRONT_DIR)/apps/office/.env ]; then \
		cp $(FRONT_DIR)/apps/office/.env.example $(FRONT_DIR)/apps/office/.env; \
		echo "  Created apps/office/.env"; \
	fi

frontend-up: frontend-env ## Start frontend apps in Docker (:5173 Client, :5174 Office)
	@echo "$(CYAN)Starting frontend containers...$(RESET)"
	$(COMPOSE) -f $(FRONT_DIR)/docker-compose.yml --project-directory $(FRONT_DIR) up -d --build

frontend-down: ## Stop frontend containers
	@echo "$(CYAN)Stopping frontend containers...$(RESET)"
	-$(COMPOSE) -f $(FRONT_DIR)/docker-compose.yml --project-directory $(FRONT_DIR) down

frontend-install: frontend-env ## Install local frontend dependencies
	@echo "$(CYAN)Installing frontend dependencies...$(RESET)"
	cd $(FRONT_DIR) && pnpm install

frontend-dev: frontend-env ## Start local frontend dev server (without Docker)
	@echo "$(CYAN)Starting frontend applications (:5173 client, :5174 office)...$(RESET)"
	cd $(FRONT_DIR) && pnpm dev

# ------------------------------------------------------------------------------
# Local Development (Databases Only)
# ------------------------------------------------------------------------------

db-up: infra-up ## Start only databases and redis for local go run
	@echo "$(CYAN)Starting service databases and caches...$(RESET)"
	$(COMPOSE) -f $(REQ_DIR)/docker-compose.yml --project-directory $(REQ_DIR) up -d
	$(COMPOSE) -f $(INSPECT_DIR)/docker-compose.yml --project-directory $(INSPECT_DIR) up -d
	$(COMPOSE) -f $(REVIEW_DIR)/docker-compose.yml --project-directory $(REVIEW_DIR) up -d
	$(COMPOSE) -f $(NOTIF_DIR)/docker-compose.yml --project-directory $(NOTIF_DIR) up -d

db-down: ## Stop local development databases
	@echo "$(CYAN)Stopping service databases...$(RESET)"
	-$(COMPOSE) -f $(REQ_DIR)/docker-compose.yml --project-directory $(REQ_DIR) down
	-$(COMPOSE) -f $(INSPECT_DIR)/docker-compose.yml --project-directory $(INSPECT_DIR) down
	-$(COMPOSE) -f $(REVIEW_DIR)/docker-compose.yml --project-directory $(REVIEW_DIR) down
	-$(COMPOSE) -f $(NOTIF_DIR)/docker-compose.yml --project-directory $(NOTIF_DIR) down

migrate-up: ## Run DB migrations for all services
	@echo "$(CYAN)Running migrations...$(RESET)"
	$(COMPOSE) -f $(REQ_DIR)/docker-compose.yml --project-directory $(REQ_DIR) --profile app up -d migrate
	$(COMPOSE) -f $(INSPECT_DIR)/docker-compose.yml --project-directory $(INSPECT_DIR) --profile app up -d migrate
	$(COMPOSE) -f $(REVIEW_DIR)/docker-compose.yml --project-directory $(REVIEW_DIR) --profile app up -d migrate
	$(COMPOSE) -f $(NOTIF_DIR)/docker-compose.yml --project-directory $(NOTIF_DIR) --profile app up -d migrate

# ------------------------------------------------------------------------------
# Status and Diagnostics
# ------------------------------------------------------------------------------

status ps: ## Show container status
	@docker ps --filter "name=appraisal" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

health: ## Check health endpoints of all services and frontends
	@echo "$(CYAN)Checking services and frontends health...$(RESET)"
	@printf "%-28s " "Client Portal (:5173):" && (curl -s -f -I http://localhost:5173 >/dev/null && echo "$(GREEN)OK$(RESET)" || echo "$(YELLOW)UNAVAILABLE$(RESET)")
	@printf "%-28s " "Office CRM (:5174):" && (curl -s -f -I http://localhost:5174 >/dev/null && echo "$(GREEN)OK$(RESET)" || echo "$(YELLOW)UNAVAILABLE$(RESET)")
	@printf "%-28s " "Keycloak (:8180):" && (curl -s -f http://localhost:8180/realms/appraisal >/dev/null && echo "$(GREEN)OK$(RESET)" || echo "$(YELLOW)UNAVAILABLE$(RESET)")
	@printf "%-28s " "request-service (:8080):" && (curl -s -f http://localhost:8080/health >/dev/null && echo "$(GREEN)OK$(RESET)" || echo "$(YELLOW)UNAVAILABLE$(RESET)")
	@printf "%-28s " "inspect-service (:8082):" && (curl -s -f http://localhost:8082/health >/dev/null && echo "$(GREEN)OK$(RESET)" || echo "$(YELLOW)UNAVAILABLE$(RESET)")
	@printf "%-28s " "notification-service (:8083):" && (curl -s -f http://localhost:8083/health >/dev/null && echo "$(GREEN)OK$(RESET)" || echo "$(YELLOW)UNAVAILABLE$(RESET)")
	@printf "%-28s " "review-service (:8084):" && (curl -s -f http://localhost:8084/health >/dev/null && echo "$(GREEN)OK$(RESET)" || echo "$(YELLOW)UNAVAILABLE$(RESET)")

urls: ## Print all endpoints and Swagger documentation links
	@echo ""
	@echo "$(BOLD)$(CYAN)Appraisal CRM - Endpoints & Web Interfaces$(RESET)"
	@echo "--------------------------------------------------------------------------------"
	@printf "$(BOLD)%-24s$(RESET) %-32s %s\n" "Component" "Address" "Description"
	@echo "--------------------------------------------------------------------------------"
	@printf "%-24s %-32s %s\n" "Client Portal" "http://localhost:5173" "Public request submission & tracking"
	@printf "%-24s %-32s %s\n" "Office Staff CRM" "http://localhost:5174" "Internal portal (appraiser / inspector)"
	@printf "%-24s %-32s %s\n" "Keycloak Admin" "http://localhost:8180" "Auth & IAM (admin / admin)"
	@printf "%-24s %-32s %s\n" "Kafka UI" "http://localhost:8090" "Kafka topics & event stream viewer"
	@printf "%-24s %-32s %s\n" "request-service API" "http://localhost:8080" "Swagger: http://localhost:8080/swagger/"
	@printf "%-24s %-32s %s\n" "inspect-service API" "http://localhost:8082" "Swagger: http://localhost:8082/swagger/"
	@printf "%-24s %-32s %s\n" "notification-service API" "http://localhost:8083" "Notification dispatch service"
	@printf "%-24s %-32s %s\n" "review-service API" "http://localhost:8084" "Swagger: http://localhost:8084/swagger/"
	@echo "--------------------------------------------------------------------------------"
	@echo "$(YELLOW)Keycloak Test Users (password: test123):$(RESET)"
	@echo "  - test-client     (role: client)"
	@echo "  - test-appraiser  (role: appraiser)"
	@echo "  - test-inspector  (role: inspector)"
	@echo "  - test-admin      (role: admin)"
	@echo ""
