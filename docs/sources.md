# Исследование источников патентных и авторских данных (Stage 0)

Документ фиксирует актуальные технические условия доступа к ключевым патентным API и открытым массивам данных (по состоянию на актуальную документацию ведомств и провайдеров), а также выбор источников для **v1** локально-ориентированного (local-first) десктопного приложения.

---

## 1. Сводная сравнительная таблица патентных источников

| Источник | Протокол и формат | Авторизация / ключ | Лимиты и квоты | Покрытие и поля (тексты, изображения, PDF, статус, семейства) | Лицензия / ToS | Качество документации | Вердикт для v1 |
|---|---|---|---|---|---|---|---|
| **Google Patents / BigQuery** (`patents-public-data`) | SQL через Google BigQuery REST / SDK (JSON) | GCP-проект + Service Account / OAuth2; биллинг для сверхлимита | Free Tier / Sandbox: **1 ТБ сканируемых данных/мес** (таблица >100M строк; без жёстких фильтров 1 запрос сжигает сотни ГБ). Скрапинг `patents.google.com` запрещён | Библиография по всему миру, `family_id`, `citation[]`, CPC/IPC; полные тексты (`claims_localized`, описания) в основном для US. **Нет прямых PDF/изображений** и актуального правового статуса | Данные IFI CLAIMS / Google Public Datasets (CC BY 4.0 для части метаданных; ToS Google Cloud). **Прямой скрапинг фронта нарушает ToS** | Хорошая (схемы BigQuery, примеры SQL на GitHub) | **Не использовать в v1** (требует GCP, нет PDF/рисунков, риски квот) |
| **EPO OPS v3.2** (Open Patent Services) | REST, нативно **XML** (`application/exchange+xml`, `ops+xml`) | Бесплатная регистрация на `developers.epo.org` → OAuth 2.0 `client_credentials` (`Bearer`) | Free Tier: **до 4 ГБ/неделю** (Пн 00:00 — Вс 24:00 GMT), средняя скорость ~1 Мбит/с, динамический Fair Use throttling. Платный flat-rate при >4 ГБ/нед | **100+ ведомств мира** (EP, WO, US, JP, CN, DE, FR, RU библиография и др.). Библиография, рефераты, формулы, описания, **INPADOC/DOCDB семейства**, **legal status** (события), **факсимильные изображения (TIFF/PNG)** (PDF собирается из страниц) | Fair Use Charter EPO (бесплатно для некоммерческого и умеренного использования до 4 ГБ/нед; обязательное соблюдение лимитов) | Высокая (Reference Guide PDF, OpenAPI/YAML, консоль на `developers.epo.org`) | **Основной источник v1** |
| **USPTO PatentsView v1 + Open Data Portal (ODP)** | REST / **JSON** (`search.patentsview.org/api/v1/`, `api.uspto.gov/api/v1/`) | Обязательный бесплатный API-ключ в заголовке `X-Api-Key` / `x-api-key` | **PatentsView:** 45 запросов/мин (HTTP 429 + `Retry-After`). **USPTO ODP:** 5 млн/нед (метаданные), 1.2 млн/нед (File Wrapper), **строго 1 активный запрос одновременно на ключ** | Только **US** (патенты и заявки). PatentsView: богатый JSON-поиск, CPC/IPC, цитирования, изобретатели/правообладатели. ODP: актуальный статус делопроизводства, **File Wrapper PDF и документы** | Public Domain (данные правительства США), ToS портала USPTO ODP и PatentsView | Хорошая (OpenAPI для ODP, DSL-справочник для PatentsView) | **Второй источник v1** (связка ODP + PatentsView) |
| **WIPO PATENTSCOPE** | **SOAP** Web Services (WSDL, XML) | Платная подписка PCT Data Products (~600–2000 CHF/год); публичного бесплатного API нет | Исторически **< 10 запросов/мин** с IP-адреса; запрет роботизированного парсинга веб-интерфейса | Международные заявки **PCT (WO)** + национальные коллекции (включая EP, US, RU, CN, JP и др.), IASR (статус), библиография, XML, TIFF, OCR PDF | Строгий подписчический договор WIPO; веб-скрапинг прямо запрещён ToS | Средняя (WSDL и руководство по Lucene-синтаксису, устаревший SOAP) | **Не использовать в v1** (платный, SOAP, строгий RPM; WO покрыт в EPO OPS) |
| **Роспатент (ФИПС)** (Открытые данные + ИС «Поисковая платформа») | **CSV / XML** дампы (Открытые данные); REST / **JSON** (API Платформы) | Открытые данные — **без ключа**; API «Поисковой платформы» — регистрация/ЕСИА или договор, `Bearer` токен | Открытые данные — без лимита запросов (локальный импорт); API Платформы — по регламенту ФИПС (публичных self-service квот без регистрации нет) | **RU** (изобретения, полезные модели, пром. образцы, заявки, а также программы ЭВМ/БД и товарные знаки). Библиография, рефераты, формулы, полные тексты, МПК | **Открытая лицензия** для наборов открытых данных ФИПС (бесплатно с указанием источника). Регламент ФИПС для API Платформы | Средняя (PDF «Описание функций API ИС Поисковая платформа», описания CSV-схем на сайте ФИПС) | **Третий источник v1** (локальные открытые данные ФИПС + опциональный API-адаптер по ключу пользователя) |

---

## 2. Детальный разбор источников

### 2.1. Google Patents / BigQuery (`patents-public-data`)

* **Доступность API и авторизация:** Google не предоставляет официального публичного REST API для `patents.google.com`. Программный доступ официально осуществляется только через **Google BigQuery** (`patents-public-data.patents.publications`, поставщик данных — IFI CLAIMS Patent Services) с использованием аккаунта Google Cloud Platform (GCP), OAuth 2.0 или Service Account.
* **Лимиты и стоимость:** В BigQuery Sandbox / Free Tier бесплатно предоставляется **1 ТБ обработанных запросов в месяц** (`bytesBilled`). Таблица `publications` содержит более 100 млн записей; запросы без жёсткой фильтрации по `country_code` или `publication_date` могут быстро исчерпать месячный лимит.
* **Лицензия и ToS:** Автоматизированный скрапинг веб-интерфейса `patents.google.com` нарушает Google Terms of Service и блокируется по IP/CAPTCHA. Использование BigQuery регулируется условиями Google Cloud Public Datasets.
* **Возвращаемые поля:**
  * Метаданные: `publication_number` (DOCDB), `application_number`, `country_code`, `kind_code`, `filing_date`, `publication_date`, `priority_date`, `inventor_harmonized[]`, `assignee_harmonized[]`, `ipc[]`, `cpc[]`.
  * Семейства и ссылки: `family_id` (simple family), `citation[]` (`publication_number`, `npl_text`, `category` — `X`/`Y`/`A`).
  * Полные тексты: `title_localized`, `abstract_localized`, `claims_localized`, `description_localized` (полнотекстовые формулы и описания доступны преимущественно для патентов США).
  * **Ограничения:** нет прямых ссылок на PDF или чертежи/сканы страниц; правовой статус ограничен по сравнению с EPO Register/OPS и USPTO ODP.
* **Синтаксис запросов:** Standard SQL (BigQuery) с обязательным использованием `UNNEST(...)` для повторяющихся структур (`RECORD REPEATED`).
* **Документация:** Хорошая — схема и примеры SQL опубликованы в Google Cloud Marketplace и официальном репозитории `google/patents-public-data` на GitHub.

**Пример HTTP-запроса (BigQuery REST API `jobs.query`) и ответа:**

```http
POST https://bigquery.googleapis.com/bigquery/v2/projects/{PROJECT_ID}/queries
Authorization: Bearer {GCP_OAUTH2_TOKEN}
Content-Type: application/json

{
  "useLegacySql": false,
  "maxResults": 10,
  "query": "SELECT publication_number, family_id, filing_date, (SELECT text FROM UNNEST(title_localized) WHERE language = 'en' LIMIT 1) AS title FROM `patents-public-data.patents.publications` WHERE country_code = 'US' AND publication_date >= 20230101 AND EXISTS(SELECT 1 FROM UNNEST(claims_localized) c WHERE LOWER(c.text) LIKE '%neural network%') LIMIT 5"
}
```

```json
{
  "kind": "bigquery#queryResponse",
  "jobComplete": true,
  "totalRows": "5",
  "totalBytesProcessed": "14829104210",
  "rows": [
    {
      "f": [
        { "v": "US-11748632-B2" },
        { "v": "79412855" },
        { "v": "20210412" },
        { "v": "Neural network inference accelerator" }
      ]
    }
  ]
}
```

---

### 2.2. EPO OPS v3.2 (Open Patent Services)

* **Доступность API и авторизация:** Стабильный REST-сервис (`https://ops.epo.org/3.2/rest-services/`). Требуется бесплатная регистрация на портале [developers.epo.org](https://developers.epo.org/), создание приложения (получение `Consumer Key` и `Consumer Secret`) и обмен их на `Bearer` токен по OAuth 2.0 (`client_credentials`).
* **Лимиты и политика Fair Use:**
  * Бесплатный тариф: до **4 ГБ трафика в неделю** (сброс с Пн 00:00 по Вс 24:00 GMT). При превышении 4 ГБ/неделю требуется платная годовая подписка (flat-rate).
  * Рекомендуемый средний поток: до **~1 Мбит/с**, а массовые выгрузки рекомендованы в непиковые часы (19:00–07:00 GMT и выходные).
  * Динамический Fair Use throttling: при резких всплесках параллельных запросов API возвращает HTTP `403`/`429`/`503` с заголовками лимитов (`X-Throttling-Control`, `X-IndividualQuotaPerHour-Used`).
* **Лицензия и ToS:** Регулируется *OPS Fair Use Charter* и условиями ЕПВ. Бесплатен для некоммерческого/исследовательского и умеренного клиентского использования в пределах квоты.
* **Возвращаемые поля и сервисы:**
  * `/published-data/search` — поиск по библиографии;
  * `/published-data/publication/docdb/{num}/biblio|abstract|claims|description|fulltext` — метаданные и тексты (заголовки, рефераты, формулы, описания);
  * `/family/publication/docdb/{num}` — **INPADOC / DOCDB семейства**;
  * `/legal/publication/docdb/{num}` — **мировые события правового статуса** (пошлины, прекращение действия, возражения, переходы прав);
  * `/published-data/images/...` — **факсимильные изображения страниц** (TIFF/PNG, включая чертежи первой страницы и полные страницы документа). Готовый многостраничный PDF одним запросом не отдаётся — клиент запрашивает индекс страниц и рендерит/собирает PDF локально;
  * `/register/publication/...` — европейский патентный реестр и Unitary Patent (UPP).
* **Формат ответов:** Нативный формат ответов поиска `/published-data/search` — **XML** (`application/exchange+xml` / `ops:world-patent-data`); клиент должен парсить XML в единую модель (в отличие от простых JSON API).
* **Синтаксис запросов (CQL — Contextual Query Language):**
  * Индексы: `ti=` / `ta=` (заголовок / заголовок+реферат), `ab=` (реферат), `pa=` (заявитель), `in=` (изобретатель), `pd=` (дата публикации `YYYYMMDD`, диапазоны `within`), `cpc=`, `ic=` (МПК).
  * Пагинация: заголовок `X-OPS-Range: 1-25` (или параметр `Range=1-25`).
* **Документация:** Очень высокая — подробный *OPS RESTful Web Services Reference Guide (PDF)*, спецификации OpenAPI/YAML и интерактивная песочница.

**Пример HTTP-запроса (получение токена, поиск CQL и ответ XML):**

```http
POST https://ops.epo.org/3.2/auth/accesstoken
Content-Type: application/x-www-form-urlencoded

grant_type=client_credentials&client_id={CONSUMER_KEY}&client_secret={CONSUMER_SECRET}
```

```http
GET https://ops.epo.org/3.2/rest-services/published-data/search?q=cpc%3D%22G06N3%2F08%22%20and%20ti%3D%22neural%22
Authorization: Bearer {ACCESS_TOKEN}
Accept: application/exchange+xml
X-OPS-Range: 1-25
```

```xml
<?xml version="1.0" encoding="UTF-8"?>
<ops:world-patent-data xmlns:ops="http://ops.epo.org" xmlns="http://www.epo.org/exchange">
  <ops:biblio-search total-result-count="1842">
    <ops:query syntax="CQL">cpc="G06N3/08" and ti="neural"</ops:query>
    <ops:range begin="1" end="25"/>
    <ops:search-result>
      <exchange-documents>
        <exchange-document system="ops.epo.org" family-id="67891234" country="EP" doc-number="3910531" kind="A1">
          <bibliographic-data>
            <publication-reference>
              <document-id document-id-type="docdb">
                <country>EP</country>
                <doc-number>3910531</doc-number>
                <kind>A1</kind>
                <date>20211117</date>
              </document-id>
            </publication-reference>
            <invention-title lang="en">Neural network training method and apparatus</invention-title>
          </bibliographic-data>
        </exchange-document>
      </exchange-documents>
    </ops:search-result>
  </ops:biblio-search>
</ops:world-patent-data>
```

---

### 2.3. USPTO: PatentsView API v1 и Open Data Portal (ODP)

USPTO разделяет аналитическую базу выданных/опубликованных патентов (**PatentsView**) и официальный оперативный портал заявок/делопроизводства (**Open Data Portal, ODP**). В связке они дают полнейшее покрытие по США в чистом **JSON**.

* **Доступность API и авторизация:**
  * **PatentsView API v1** (`https://search.patentsview.org/api/v1/patent/`): обязательный бесплатный ключ через сервис-портал PatentsView, передаётся в `X-Api-Key: {KEY}`.
  * **USPTO ODP API v1** (`https://api.uspto.gov/api/v1/patent/applications/search`): обязательный бесплатный ключ через аккаунт USPTO.gov, передаётся в `x-api-key: {KEY}`.
* **Лимиты и параллелизм:**
  * **PatentsView:** до **45 запросов в минуту** на ключ (при превышении — `HTTP 429` и заголовок `Retry-After`).
  * **USPTO ODP:** общий пул **5 000 000 вызовов/неделю** для метаданных и **1 200 000 вызовов/неделю** для документов Patent File Wrapper (сброс в воскресенье 00:00 UTC); для bulk-файлов — до 5 файлов за 10 с. **Важное ограничение ODP:** строго **1 активный одновременный HTTP-запрос на один API-ключ** (клиент обязан ставить запросы к ODP в последовательную очередь).
* **Лицензия и ToS:** Официальные данные правительства США находятся в общественном достоянии (Public Domain), без коммерческих ограничений при соблюдении rate limits.
* **Возвращаемые поля:**
  * **PatentsView:** `patent_id`, `patent_title`, `patent_abstract`, `patent_date`, `inventors[]`, `assignees[]`, `cpc_current[]`, `ipcr[]`, `us_patent_citations[]`, `foreign_citations[]`, отдельные эндпоинты для формул/описаний.
  * **USPTO ODP:** `applicationNumberText`, `patentNumber`, `filingDate`, `grantDate`, `applicationMetaData` (статус `applicationStatusDescriptionText`, инспектор, арт-юнит, тип сущности), `cpcClassificationBag`, `applicantBag`, `inventorBag`, `continuityData` (родительские/дочерние заявки) и **ссылки на скачивание официальных PDF-документов дела (File Wrapper)**.
* **Синтаксис запросов:**
  * **PatentsView:** JSON DSL (`_and`, `_or`, `_not`, `_eq`, `_gte`, `_lte`, `_contains`, `_text_all`, `_text_any`, `_text_phrase`) через `POST` JSON или URL-encoded `?q=...&f=[...]`.
  * **USPTO ODP:** JSON/REST параметры поиска (`q`, фильтры, `pagination.offset`/`limit`, выбор полей).
* **Документация:** Хорошая — детальная спецификация OpenAPI в USPTO ODP и документация DSL + R/Python-примеры в PatentsView.

**Пример HTTP-запроса и JSON-ответа (PatentsView v1):**

```http
POST https://search.patentsview.org/api/v1/patent/
X-Api-Key: {PATENTSVIEW_API_KEY}
Content-Type: application/json

{
  "q": {
    "_and": [
      { "_gte": { "patent_date": "2023-01-01" } },
      { "_text_phrase": { "patent_title": "machine learning" } }
    ]
  },
  "f": ["patent_id", "patent_title", "patent_date", "cpc_current"],
  "o": { "size": 2 }
}
```

```json
{
  "error": false,
  "count": 2,
  "total_hits": 418,
  "patents": [
    {
      "patent_id": "11625641",
      "patent_title": "Machine learning system for patent classification",
      "patent_date": "2023-04-11",
      "cpc_current": [
        {
          "cpc_section_id": "G",
          "cpc_class_id": "G06",
          "cpc_subclass_id": "G06N",
          "cpc_group_id": "G06N 20/00",
          "cpc_type": "primary"
        }
      ]
    }
  ]
}
```

**Пример ответа USPTO ODP (`GET https://api.uspto.gov/api/v1/patent/applications/search`):**

```json
{
  "total": 1250,
  "count": 1,
  "offset": 0,
  "limit": 25,
  "patentFileWrapperDataBag": [
    {
      "applicationNumberText": "14412875",
      "filingDate": "2014-07-15",
      "patentNumber": "10123456",
      "grantDate": "2019-05-12",
      "applicationMetaData": {
        "inventionTitle": "EXAMPLE INVENTION TITLE FOR A SYSTEM AND METHOD",
        "applicationStatusDescriptionText": "Patented Case"
      },
      "cpcClassificationBag": ["G06F 17/30", "H04L 67/02"],
      "applicantBag": [{ "applicantName": "ACME TECHNOLOGIES INC." }],
      "inventorBag": [{ "inventorName": "Smith, John", "countryName": "United States" }]
    }
  ]
}
```

---

### 2.4. WIPO PATENTSCOPE

* **Доступность API и авторизация:** Бесплатного публичного REST/SOAP API для автоматизированного поиска **не существует**. Программный доступ предоставляется только в рамках платной подписки **PCT Data Products and Services** через **SOAP Web Service** (WSDL, аутентификация по учётной записи подписчика).
* **Лимиты и стоимость:** Стоимость подписки составляет порядка **600–2000 CHF в год** (зависит от уровня: только библиография или полный доступ с документами/изображениями). Пропускная способность для SOAP ограничена — **менее 10 операций в минуту** с одного IP.
* **Лицензия и ToS:** Условия использования PATENTSCOPE строго запрещают любой автоматизированный сбор данных (web scraping / bots) с публичного веб-интерфейса. Массовая загрузка возможна только через платные SFTP/Data Products фиды.
* **Возвращаемые поля:** Библиография PCT (`WO`) и участвующих национальных ведомств, статус международной заявки (`IASR` — International Application Status Report), пакеты XML, изображения TIFF и OCR PDF-памфлеты.
* **Синтаксис запросов:** Lucene-ориентированный синтаксис без пробелов после двоеточия (например, `EN_TI:("wind turbine" AND electric) AND EN_AB:solar`, поддерживается стемминг Портера и буст `^10`).
* **Документация:** Средняя — WSDL-описание операций (`search`, `getBiblio`, `getIASR`) и руководство по поисковому синтаксису на сайте WIPO.

**Пример SOAP-запроса и XML-ответа (WIPO PATENTSCOPE Web Service):**

```http
POST https://patentscope.wipo.int/patentscope-ws/services/PatentScopeService
Content-Type: text/xml; charset=utf-8
SOAPAction: "search"

<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/"
                  xmlns:ws="http://www.wipo.int/patentscope/ws">
  <soapenv:Header/>
  <soapenv:Body>
    <ws:search>
      <query>EN_TI:(neural AND network) AND IC:G06N</query>
      <maxResults>10</maxResults>
    </ws:search>
  </soapenv:Body>
</soapenv:Envelope>
```

```xml
<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/">
  <soapenv:Body>
    <ws:searchResponse xmlns:ws="http://www.wipo.int/patentscope/ws">
      <result>
        <totalCount>245</totalCount>
        <docId>WO2023101234</docId>
        <publicationDate>2023-06-08</publicationDate>
        <title lang="en">Method for training neural networks</title>
      </result>
    </ws:searchResponse>
  </soapenv:Body>
</soapenv:Envelope>
```

---

### 2.5. Роспатент (ФИПС): Открытые данные и ИС «Поисковая платформа»

Доступ к российским патентным данным разделён на два контура:

1. **Открытые данные Роспатента/ФИПС (`rospatent.gov.ru` / `fips.ru`, раздел «Открытые данные»):**
   * **Авторизация и лимиты:** Ключ не требуется, скачивание открытых массивов **CSV / XML** свободно (обновление обычно ежемесячное).
   * **Лицензия:** Открытая лицензия РФ — бесплатное и бессрочное повторное использование, включая локальную индексацию, при условии указания источника.
   * **Покрытие:** Реестры изобретений, полезных моделей, промышленных образцов, а также товарных знаков, **программ для ЭВМ и баз данных**. Идеально для локального индекса SQLite FTS5 в desktop-приложении.
2. **ИС «Поисковая платформа» (`searchplatform.rospatent.gov.ru`, API `/patsearch/v0.2/...`):**
   * **Авторизация и доступность:** Веб-интерфейс бесплатен 24/7 для пользователей. Программный API (`Bearer` токен) **не имеет открытой self-service выдачи ключей** для анонимных разработчиков — требуется регистрация через ЕСИА / портал Онлайн Роспатента или договор/заявка в ФИПС.
   * **Тарифы и лимиты:** Базовый доступ для госзадач/образования по согласованию с ФИПС; высоконагруженные коммерческие интеграции тарифицируются по прейскуранту ФИПС.
   * **Возвращаемые поля и синтаксис:** Поиск по полям `PN` (номер), `DP` (дата публикации), `AD` (дата подачи), `AB` (реферат), `CL` (формула), `ALL_TEXT` (полный текст), МПК, заявители, авторы, библиография и тексты РФ/СНГ/мира; формат обмена JSON.
   * **Документация:** Средняя — официальный PDF-документ «Описание функций API ИС Поисковая платформа» на портале ФИПС/Роспатента; публичной интерактивной Swagger-страницы без авторизации нет.

**Пример HTTP-запроса и JSON-ответа (контур API Поисковой платформы Роспатента, `Bearer`-авторизация):**

```http
POST https://searchplatform.rospatent.gov.ru/patsearch/v0.2/search
Authorization: Bearer {ROSPATENT_ACCESS_TOKEN}
Content-Type: application/json
Accept: application/json

{
  "q": "нейронная сеть",
  "limit": 10,
  "offset": 0,
  "filter": {
    "country": ["RU"],
    "date_published": { "gte": "20230101" }
  }
}
```

```json
{
  "total": 142,
  "hits": [
    {
      "id": "RU2798412C1",
      "common": {
        "publication_date": "2023.06.21",
        "document_number": "2798412",
        "kind": "C1",
        "publishing_office": "RU",
        "classification": { "ipc": [{ "fullname": "G06N 3/08" }] }
      },
      "biblio": {
        "ru": {
          "title": "Способ обучения сверточной нейронной сети",
          "applicant": [{ "name": "ООО «Технологии анализа»" }],
          "inventor": [{ "name": "Иванов И.И." }]
        }
      },
      "snippet": {
        "description": "...позволяет снизить вычислительную сложность..."
      }
    }
  ]
}
```

> **Примечание:** Точная схема путей и полей API ИС «Поисковая платформа» зависит от версии регламента ФИПС (документ «Описание функций API ИС Поисковая платформа»); приведённый JSON иллюстрирует типовую структуру ответа сервиса `/patsearch/v0.2/search`.

---

## 3. Рекомендация источников для v1 (обоснование)

Для десктопного **local-first** приложения v1 критичны:
1. **Бесплатный и легальный доступ для конечного пользователя** (без платных подписок в $600–2000/год и без облачных счетов GCP).
2. **Широкое мировое и российское покрытие** + наличие полных текстов, формул, правового статуса, семейств (INPADOC/DOCDB) и визуальных материалов (PDF / сканы страниц).
3. **Устойчивость в офлайн/ограниченном режиме** (кэширование в SQLite + импорт локальных датасетов).

### Выбранная связка из 3 источников для v1:

1. **EPO OPS v3.2 (основной глобальный источник)**
   * Закрывает >100 юрисдикций (EP, WO/PCT, US, JP, CN, DE, FR и базовую RU-библиографию).
   * Бесплатный OAuth2-тариф до 4 ГБ/неделю с запасом достаточен для индивидуального исследователя или локального бюро при агрессивном локальном кэшировании в SQLite (`drift`).
   * Единственный бесплатный API, дающий одновременно **INPADOC/DOCDB семейства**, **историю правового статуса** и **факсимильные изображения страниц (TIFF/PNG)** для локальной сборки/просмотра чертежей.

2. **USPTO Open Data Portal (ODP) + PatentsView API v1 (источник по США)**
   * Чистый JSON-поиск (PatentsView: 45 req/min, глубокая фильтрация по CPC, цитированиям, правообладателям) + официальные статусы заявок и **прямые PDF/документы делопроизводства (File Wrapper)** из USPTO ODP.
   * Полностью бесплатно (Public Domain), при соблюдении 1-поточной очереди для ODP.

3. **Роспатент / ФИПС — Открытые данные (CSV/XML) + опциональный адаптер API «Поисковой платформы»**
   * Локальный импорт официальных CSV/XML наборов ФИПС в SQLite FTS5 обеспечивает мгновенный **100% офлайн-поиск по российским патентам, полезным моделям и программам ЭВМ/БД** без необходимости проходить бюрократическую регистрацию API для каждого пользователя.
   * Для корпоративных или зарегистрированных пользователей, получивших официальный токен ФИПС, подключается адаптер `RospatentApiProvider` (в режиме BYOK — пользователь вводит свой токен в настройках).

---

## 4. Источники по авторским правам, публикациям и программам ЭВМ (для Stage 13)

На этапе Stage 13 приложение расширяется проверкой непатентных объектов интеллектуальной собственности и уровня техники (NPL — Non-Patent Literature):

| Реестр / API | Охват | Доступ и авторизация | Лимиты | Формат и заметки |
|---|---|---|---|---|
| **CrossRef API** (`api.crossref.org`) | >180 млн научных публикаций, книг, конференций (DOI, ORCID, авторы, ссылки, гранты) | Бесплатно, без ключа. Для **Polite Pool** передаётся `mailto=...` или `User-Agent` с email | Polite Pool: **10 req/s** (одиночные DOI), **3 req/s** (поисковые списки), concurrency 3. Public Pool: ~1 req/s | REST / **JSON**. Ключевой источник для поиска научной литературы (prior art) и проверки публикаций |
| **OpenLibrary API** (`openlibrary.org/search.json`) и **WorldCat (OCLC)** | Книги, издания, авторы, ISBN, обложки; WorldCat — глобальный библиотечный каталог | **OpenLibrary:** бесплатно без ключа, обязателен информативный `User-Agent`. **WorldCat:** платная/партнёрская интеграция OCLC (WSKey/OAuth2) | **OpenLibrary:** без жёсткого числа, но агрессивный парсинг блокируется (рекомендуется параметр `fields=...` + месячные дампы) | REST / **JSON** (OpenLibrary также YAML/RDF). Важно: WorldCat не является правовым реестром авторских прав |
| **US Copyright Office Public Catalog / CPRS** (`publicrecords.copyright.gov`) | Официальный каталог регистраций авторских прав США (после 1978 г. + оцифрованные исторические карточки) | Бесплатный веб-доступ (Copyright Public Records System); массовые выгрузки (bulk data) доступны официально от USCO | Ограничения на автоматизированный веб-доступ; для локальных баз рекомендуется bulk data | Веб-поиск + bulk-выгрузки XML/структурированных записей правообладателей и передач прав |
| **Роспатент (ФИПС) — Реестры программ для ЭВМ и БД** | Официальная регистрация программ для ЭВМ и баз данных в РФ (номера свидетельств, правообладатели, авторы, даты) | Бесплатные наборы в разделе «Открытые данные» ФИПС (**CSV/XML**) по Открытой лицензии + веб-поиск на `searchplatform.rospatent.gov.ru` | Без лимитов при локальном импорте CSV/XML | **CSV / XML**. В v1/Stage 13 легко интегрируется в ту же локальную базу SQLite, что и патентные наборы ФИПС |
