# PostgreSQL HA – infrastruktura bazodanowa sklepu internetowego

## 1. Cel projektu

Celem projektu jest zbudowanie wysoko dostępnej warstwy bazodanowej dla przykładowego sklepu internetowego.

Rozwiązanie obejmuje konfigurację klastra PostgreSQL z automatycznym przełączaniem lidera, rozdzielanie ruchu odczytu i zapisu, pooling połączeń, wykonywanie kopii zapasowych, odtwarzanie danych do określonego punktu w czasie, partycjonowanie tabel oraz migrację schematu bez konieczności planowanego przestoju.

Projekt został przygotowany w środowisku Ubuntu działającym w WSL.

## 2. Architektura środowiska

W projekcie wykorzystano następujące komponenty:

| Komponent | Zastosowanie |
|---|---|
| PostgreSQL 18 | Relacyjna baza danych |
| Patroni | Zarządzanie klastrem i automatyczny failover |
| etcd | Distributed Configuration Store (DCS) |
| HAProxy | Rozdzielanie ruchu odczytu i zapisu |
| PgBouncer | Pooling połączeń z bazą danych |
| pg_basebackup | Wykonywanie kopii fizycznych |
| WAL archiving | Archiwizacja dzienników transakcyjnych |
| systemd timer | Automatyczna konserwacja partycji |

### 2.1. Węzły PostgreSQL

Klaster składa się z trzech instancji PostgreSQL zarządzanych przez Patroni.

| Węzeł | Port PostgreSQL | Port REST Patroni |
|---|---:|---:|
| node1 | 5433 | 8008 |
| node2 | 5434 | 8009 |
| node3 | 5435 | 8010 |

Węzły wykorzystują replikację strumieniową PostgreSQL. Patroni odpowiada za monitorowanie stanu instancji oraz wybór nowego lidera w przypadku awarii.

### 2.2. Punkty dostępu

| Usługa | Adres |
|---|---|
| HAProxy – zapisy | `127.0.0.1:5000` |
| HAProxy – odczyty | `127.0.0.1:5001` |
| PgBouncer | `127.0.0.1:6432` |
| etcd | `127.0.0.1:2379` |

HAProxy wykorzystuje endpointy REST Patroni do sprawdzania roli poszczególnych węzłów.

- Ruch zapisujący jest kierowany do aktualnego lidera.
- Ruch odczytujący jest kierowany do dostępnych replik.
- PgBouncer zapewnia pooling połączeń w trybie `transaction`.

Aplikacja testowa korzysta z PgBouncer jako punktu dostępu do bazy danych.

## 3. Konfiguracja

Pliki konfiguracyjne projektu znajdują się w katalogu `config/`.

```text
config/
├── etcd/
│   └── etcd.yml
├── haproxy/
│   └── haproxy.cfg
├── patroni/
│   ├── node1.yml
│   ├── node2.yml
│   ├── node3.yml
│   └── patroni-node@.service
├── maintain-partitions.service
└── maintain-partitions.timer
```

Konfiguracje przechowywane w repozytorium nie powinny zawierać rzeczywistych haseł ani innych danych uwierzytelniających.

Sekrety wykorzystywane przez środowisko laboratoryjne są przechowywane poza repozytorium, z ograniczonymi uprawnieniami dostępu.

## 4. PgBouncer i uwierzytelnianie

PgBouncer został skonfigurowany w trybie:

`pool_mode = transaction`

Do uwierzytelniania wykorzystano:

- `auth_type = scram-sha-256`,
- `auth_query`,
- dedykowaną funkcję `pgbouncer.user_lookup()`,
- użytkownika technicznego `pgbouncer_auth`.

Funkcja `auth_query` pobiera informacje o użytkownikach z katalogu PostgreSQL. Zastosowano `SECURITY DEFINER` oraz ograniczony `search_path`.

Hasła i weryfikatory haseł nie są przechowywane w repozytorium.

## 5. Backup, archiwizacja WAL i PITR

W projekcie skonfigurowano wykonywanie kopii fizycznych za pomocą `pg_basebackup`.

Kopie przechowywane są poza katalogiem repozytorium.

Włączono również archiwizację WAL z parametrami:

- `archive_mode = on`,
- `archive_timeout = 60s`.

Poprawność wykonanej kopii sprawdzono za pomocą `pg_verifybackup`.

Przeprowadzono test Point-in-Time Recovery (PITR):

1. Wykonano kopię bazową.
2. Zapisano dane testowe.
3. Wybrano punkt odtworzenia w czasie.
4. Odtworzono kopię na osobnej instancji PostgreSQL.
5. Zweryfikowano stan odtworzonych danych.

Test potwierdził, że rekord zapisany po wybranym punkcie odtworzenia nie był obecny w odtworzonej bazie.

## 6. Partycjonowanie tabeli zdarzeń

Tabela `event_log` została podzielona na partycje miesięczne według kolumny `event_time`.

Zastosowano następujące funkcje PostgreSQL:

| Funkcja | Zadanie |
|---|---|
| `create_event_partition()` | Tworzenie partycji dla wskazanego miesiąca |
| `maintain_event_partitions()` | Zapewnienie partycji dla bieżącego i dwóch kolejnych miesięcy |
| `drop_old_event_partitions()` | Usuwanie partycji starszych niż 12 miesięcy |

Automatyczna konserwacja partycji jest uruchamiana przez systemd timer.

Pliki harmonogramu:

- `config/maintain-partitions.service`
- `config/maintain-partitions.timer`

Skrypt wykonujący operacje:

- `scripts/maintain_partitions.sh`

## 7. Migracja expand–contract

Przeprowadzono migrację tabeli `test_ha` z wykorzystaniem wzorca expand–contract.

Migracja została podzielona na trzy etapy:

| Plik | Operacja |
|---|---|
| `001_expand_message.sql` | Dodanie nowej kolumny `message_v2` |
| `002_sync_message.sql` | Utworzenie triggera synchronizującego dane i uzupełnienie istniejących rekordów |
| `003_contract_message.sql` | Usunięcie starej kolumny i zmiana nazwy nowej |

Przed etapem contract sprawdzono synchronizację danych pomiędzy kolumnami.

Test potwierdził prawidłowe działanie synchronizacji przy wstawianiu i aktualizowaniu rekordów.

## 8. Test automatycznego failoveru

Przeprowadzono test awaryjny polegający na zatrzymaniu usługi Patroni na węźle będącym aktualnym liderem.

Przebieg testu:

1. Zapisano rekord kontrolny przez PgBouncer.
2. Zatrzymano usługę `patroni-node@2`.
3. Patroni wykrył niedostępność lidera i przeprowadził wybór nowego lidera.
4. Nowym liderem został `node3`.
5. Sprawdzono dostępność bazy przez PgBouncer.
6. Zweryfikowano obecność rekordu kontrolnego.
7. Ponownie uruchomiono `node2`, który dołączył do klastra jako replika.

### 8.1. Wyniki testu

| Parametr | Wynik | Wymaganie |
|---|---:|---:|
| RTO | 18,063 s | maks. 120 s |
| Utrata rekordu kontrolnego | 0 | brak utraty badanego zapisu |
| Stan klastra po teście | 3 aktywne węzły | 3 węzły |

Rekord kontrolny `HA_FAILOVER_BEFORE` o identyfikatorze `35` był dostępny po przełączeniu lidera.

Szczegółowy przebieg i wyniki testu opisano w pliku `reports/failover-report.md`.

### 8.2. Interpretacja wyników

Zmierzony czas RTO wyniósł około 18 sekund, co oznacza spełnienie przyjętego wymagania maksymalnie 120 sekund.

Rekord kontrolny przetrwał przełączenie, dlatego w przeprowadzonym teście nie zaobserwowano utraty tego zapisu.

Nie oznacza to jednak gwarancji RPO równego zero. Zastosowana replikacja jest asynchroniczna, więc w przypadku innego momentu awarii niezreplikowane transakcje mogą zostać utracone.

## 9. Struktura repozytorium

```text
lekcja-19-cz-2/
├── config/
│   ├── etcd/
│   ├── haproxy/
│   ├── pgbouncer/
│   │   └── pgbouncer.ini
│   ├── patroni/
│   ├── maintain-partitions.service
│   └── maintain-partitions.timer
├── reports/
│   └── failover-report.md
├── scripts/
│   └── maintain_partitions.sh
├── sql/
│   ├── partitions.sql
│   └── migrations/
│       ├── 001_expand_message.sql
│       ├── 002_sync_message.sql
│       └── 003_contract_message.sql
└── README.md
```

## 10. Ograniczenia środowiska

Wszystkie trzy instancje PostgreSQL działają na jednej maszynie Ubuntu WSL, na osobnych portach i w osobnych katalogach danych.

Takie rozwiązanie umożliwia demonstrację:

- replikacji strumieniowej,
- zarządzania klastrem przez Patroni,
- automatycznego przełączania lidera,
- rozdzielania ruchu przez HAProxy,
- obsługi połączeń przez PgBouncer,
- wykonywania backupu i odtwarzania PITR.

Nie zapewnia jednak odporności na awarię fizycznego hosta, systemu operacyjnego, dysku ani infrastruktury sieciowej.

Test failoveru dotyczył zatrzymania usługi na jednym z węzłów, a nie awarii całej maszyny.

## 11. Podsumowanie

W ramach zadania zbudowano i przetestowano laboratoryjne środowisko wysokiej dostępności PostgreSQL dla przykładowego sklepu internetowego.

Zrealizowano konfigurację klastra Patroni z etcd, rozdzielanie ruchu odczytu i zapisu przez HAProxy, pooling połączeń PgBouncer, backup fizyczny, archiwizację WAL, odtwarzanie PITR, automatyczne zarządzanie partycjami oraz migrację schematu w modelu expand–contract.

Przeprowadzony test awaryjny potwierdził automatyczne przełączenie lidera. Zmierzony czas RTO wyniósł 18,063 sekundy, a rekord kontrolny zapisany przed awarią pozostał dostępny po przełączeniu.

**Wynik projektu:** podstawowe mechanizmy wysokiej dostępności, ochrony danych i utrzymania bazy danych zostały skonfigurowane oraz sprawdzone w środowisku laboratoryjnym.

Projekt ma charakter edukacyjny. Pełne potwierdzenie odporności na awarie infrastruktury wymagałoby uruchomienia węzłów na niezależnych maszynach i przeprowadzenia dodatkowych testów awaryjnych.
