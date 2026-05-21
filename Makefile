.PHONY: up down restart seed test stride health logs clean help

# BBG677 Demo Makefile — Kolaylık Komutları
# Kullanım: make <hedef>

help:
	@echo "BBG677 Demo Komutları:"
	@echo "  make up        — Tüm sistemi başlat"
	@echo "  make down      — Sistemi durdur ve temizle"
	@echo "  make restart   — Yeniden başlat"
	@echo "  make seed      — Örnek veri yükle"
	@echo "  make test      — S1-S5 testleri çalıştır"
	@echo "  make stride    — STRIDE doğrulaması"
	@echo "  make health    — Servis sağlık kontrolü"
	@echo "  make logs      — Tüm container logları"
	@echo "  make clean     — Temizle (volume dahil)"

up:
	bash demo.sh

down:
	bash demo.sh --down

restart: down up

seed:
	bash seed.sh

test:
	cd tests && chmod +x run-all.sh scenarios/*.sh helpers/*.sh && ./run-all.sh

stride:
	cd threat-model && chmod +x stride-validation.sh tests/*.sh && ./stride-validation.sh

health:
	@echo "=== Backend ===" && curl -sf http://localhost:4000/health | python3 -m json.tool 2>/dev/null || echo "ERR"
	@echo "=== IPFS ===" && curl -sf http://localhost:3100/health | python3 -m json.tool 2>/dev/null || echo "ERR"
	@echo "=== HSM ===" && curl -sf http://localhost:3200/api/keys/health | python3 -m json.tool 2>/dev/null || echo "ERR"

logs:
	docker compose -f ipfs/docker-compose-ipfs.yaml \
	              -f hsm/docker-compose-hsm.yaml \
	              -f backend/docker-compose-backend.yaml logs -f --tail=50

clean:
	bash demo.sh --down
	docker volume prune -f
	docker image prune -f
	find . -name "*.log" -path "*/results/*" -delete 2>/dev/null || true
