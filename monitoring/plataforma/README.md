# Esqueleto de observabilidad

Lo que monta el perfil `observabilidad` cuando `OBSERVABILIDAD_DIR` no está en `.env`:
nada que alerte y ningún panel, solo lo justo para que los servicios arranquen.

Desde la Semana 21 la configuración de verdad es tuya y vive en `infra/plataforma`,
en `observabilidad/`, con esta misma forma:

```
observabilidad/
├── prometheus/      # reglas de grabación y de alerta (*.yml)
├── alertmanager/    # alertmanager.yml
└── grafana/         # paneles (*.json)
```

Ver la [práctica 01 de la Semana 21](../../bootcamp/week-21-observabilidad_slo_y_troubleshooting/2-practicas/01-encender-la-observabilidad.md).
