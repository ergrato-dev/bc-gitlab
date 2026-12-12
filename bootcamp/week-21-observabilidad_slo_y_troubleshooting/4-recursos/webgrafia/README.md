# 🔗 Enlaces — Semana 21

Comprobados en diciembre de 2026 contra la documentación de GitLab 19.5, Prometheus 3.16, Loki 3.7, Alloy 1.22 y Grafana 13.3.

## Los que vas a tener abiertos toda la semana

| Enlace | Para qué |
|---|---|
| [PromQL — Querying basics](https://prometheus.io/docs/prometheus/latest/querying/basics/) | Selectores, rangos y subconsultas |
| [Unit testing for rules](https://prometheus.io/docs/prometheus/latest/configuration/unit_testing_rules/) | `input_series`, `alert_rule_test` y `exp_annotations` |
| [Alertmanager — Configuration](https://prometheus.io/docs/alerting/latest/configuration/) | `route`, `webhook_config`, `credentials_file` e `inhibit_rules` |
| [LogQL](https://grafana.com/docs/loki/latest/query/) | Selectores de flujo, `| json`, filtros y consultas de métricas |
| [GitLab metrics](https://docs.gitlab.com/administration/monitoring/prometheus/gitlab_metrics/) | Qué métrica publica cada componente de la instancia |

## GitLab

| Enlace | Para qué |
|---|---|
| [Monitoring GitLab with Prometheus](https://docs.gitlab.com/administration/monitoring/prometheus/) | Los exportadores del Omnibus y cómo usar un Prometheus externo |
| [Log system](https://docs.gitlab.com/administration/logs/) | Qué guarda cada log, sus campos JSON y `correlation_id` |
| [Puma](https://docs.gitlab.com/administration/operations/puma/) | Workers, hilos y la memoria que cuestan |
| [Sidekiq health check](https://docs.gitlab.com/administration/sidekiq/sidekiq_health_check/) | El servidor de métricas de Sidekiq (`8082`, el que lee tu Prometheus) y el de salud (`8092`) |
| [Runner monitoring](https://docs.gitlab.com/runner/monitoring/) | `listen_address` y las métricas del runner |
| [Alerts](https://docs.gitlab.com/operations/incident_management/alerts/) | Estados de una alerta y su relación con las incidencias |
| [Integrations (alerts)](https://docs.gitlab.com/operations/incident_management/integrations/) | Integración Prometheus y HTTP, `fingerprint`, `end_time` y el tier de cada una |
| [Scheduled pipelines](https://docs.gitlab.com/ci/pipelines/schedules/) | Programas, sus variables y `play` |

## El resto del stack

| Enlace | Para qué |
|---|---|
| [Migrate from Promtail to Alloy](https://grafana.com/docs/alloy/latest/set-up/migrate/from-promtail/) | Por qué Promtail está *deprecated* y la equivalencia de su configuración |
| [Grafana provisioning](https://grafana.com/docs/grafana/latest/administration/provisioning/) | Fuentes de datos y paneles desde archivos, `allowUiUpdates` |
| [Trivy — SBOM](https://trivy.dev/docs/latest/target/sbom/) | `trivy sbom` y los formatos que entiende |

---

[← Volver a la Semana 21](../../README.md)
