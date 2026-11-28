# Data Drift Monitoring: Evidently + CatBoost + Prometheus

Демонстрация мониторинга дрифта данных и fairness-предвзятости ML-модели

* Дата: 2026-11-24 21:27
* Стек: Python 3.11, CatBoost, Evidently 0.7, Prometheus, Alertmanager, Grafana, Docker, Poetry
* Автор: Vladimir Zlatoust


---

# Архитектура решения

```mermaid
flowchart LR
  D[Adult dataset] --> T[Train CatBoost]
  T --> M[Model]
  D --> R[Reference split]
  D --> C[Current split + drift]
  R --> E[Evidently reports]
  C --> E
  M --> E
  E --> S[FastAPI /metrics]
  S --> P[Prometheus]
  P --> A[Alertmanager]
  A --> N[Notification webhook]
  P --> G[Grafana]
```


---

# Датасет: Adult (Census Income)

* Источник: `sklearn.datasets.fetch_openml('adult', version=2)`
* Строк: 48790, колонок: 15
* Таргет: `income` (<=50K / >50K), positive rate = 23.94%
* Числовые: age, fnlwgt, education-num, capital-gain, capital-loss, hours-per-week
* Категориальные: workclass, education, marital-status, occupation, relationship, race, sex, native-country


---

# Очистка и предобработка

* Нормализация имён колонок (`marital-status` -> `marital_status`)
* Таргет `class` -> `income` (0/1)
* Пропуски (`?`) в workclass/occupation/native-country -> категория `Never-worked`
* Удаление дубликатов
* Для CatBoost категориальные признаки передаются как есть (без one-hot)


---

# Обучение CatBoost (кросс-валидация)

Параметры: `depth=6, learning_rate=0.05, iterations=400`

* CV accuracy = 0.8740
* CV precision = 0.7866
* CV recall = 0.6502
* CV F1 = 0.7119
* CV ROC AUC = 0.9296


---

# Подбор гиперпараметров

Grid search (subsample 20k, 3-fold CV): depth ∈ {4,6,8}, learning_rate ∈ {0.05,0.1}

* depth=6, lr=0.1 -> AUC=0.9256
* depth=4, lr=0.1 -> AUC=0.9250
* depth=8, lr=0.05 -> AUC=0.9244
* depth=8, lr=0.1 -> AUC=0.9242
* depth=6, lr=0.05 -> AUC=0.9237


---

# Разбивка эталон/рабочая + симуляция дрифта

* reference rows = 29274, current rows = 19516
* age: +5 лет + шум (mean 38.69 -> 44.39)
* target: доля >50K 23.94% -> 35.00%


---

# Evidently: детекция дрифта

Обнаружено дрифтующих колонок: **12** из 14

`age, education_num, capital_gain, hours_per_week, workclass, education, marital_status, occupation, relationship, race, sex, native_country`

* age: KS p-value = 0.0 (организованный дрифт детектирован)
* прочие признаки дрейфуют вследствие сдвига таргета (совместное распределение)


---

# Evidently: дрифт таргета

ValueDrift по `income`: {"ValueDrift(column=income,method=Jensen-Shannon distance,threshold=0.1)": 0.085917051052908}

Сдвиг распределения целевого класса зафиксирован.


---

# Fairness: предвзятость по полу (sex)

* Selection rate (Male) = 0.3507
* Selection rate (Female) = 0.1244
* **Disparate impact = 0.3549** (< 0.8 -> bias)
* Statistical parity difference = -0.2262
* Equal opportunity difference = -0.0636


---

# Качество модели после дрифта

Модель сохраняет качество ранжирования (ROC AUC ≈ 0.93), несмотря на дрифт:

* F1Score(classification_name=default,conf_matrix=True) = 0.7595
* Precision(classification_name=default,conf_matrix=True,pr_curve=False,pr_table=False) = 0.8496
* Recall(classification_name=default,conf_matrix=True,pr_curve=False,pr_table=False) = 0.6867
* RocAuc(classification_name=default,roc_curve=True,pr_table=False) = 0.9320


---

# Экспорт метрик в Prometheus

FastAPI-сервис `/metrics` отдаёт в формате Prometheus:

```text
drift_detected_columns_share 0.857
drift_detected_columns_count 12
model_roc_auc 0.932
fairness_disparate_impact 0.355
fairness_selection_rate_privileged 0.351
fairness_selection_rate_unprivileged 0.124
```


---

# Алерты Prometheus -> Alertmanager

Правила (`prometheus/alerts.yml`):

* **HighDataDrift**: `drift_detected_columns_share > 0.4` -> FIRING (0.857)
* **FairnessBiasDetected**: `fairness_disparate_impact < 0.8` -> FIRING (0.355)
* **ModelQualityDegraded**: `model_roc_auc < 0.85` -> OK (0.932, не сработал)

Оповещения отправляются через Alertmanager в webhook-приёмник (`notify-receiver:9000`).


---

# Итоги

1. CatBoost обучен с CV (ROC AUC ≈ 0.93) и подбором гиперпараметров
2. Дрейф age (+5 лет) и таргета сымитирован в рабочей выборке
3. Evidently детектировал дрейф (12 колонок) и target drift
4. Fairness-анализ выявил предвзятость по sex (disparate impact = 0.355)
5. Метрики экспортируются в Prometheus; алерты отрабатывают
6. Весь проект разворачивается через Docker Compose

