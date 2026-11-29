.DEFAULT_GOAL := help
.PHONY: help quickstart decide down smoke

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-12s %s\n", $$1, $$2}'

quickstart: ## Self-hosted Flagsmith + sample app + simulated A/B experiment + results page
	selfhost/quickstart.sh

decide: ## End the experiment with the registered rule's outcome
	selfhost/quickstart.sh --decide

down: ## Stop and delete everything (containers, volumes, selfhost/.state)
	selfhost/quickstart.sh --down

smoke: ## Run the quickstart from nothing, check it, tear it down (about 6 minutes)
	selfhost/starter/smoke.sh
