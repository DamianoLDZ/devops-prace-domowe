# Raport z testu awaryjnego PostgreSQL HA

## Środowisko
- PostgreSQL 18.6
- Patroni 4.1.0
- etcd 3.5.16
- HAProxy 3.2.25
- PgBouncer 1.25.1
- Trzy instancje PostgreSQL na jednej maszynie Ubuntu WSL.

## Przebieg testu
1. Zapisano rekord kontrolny `HA_FAILOVER_BEFORE` przez PgBouncer.
2. Zatrzymano usługę Patroni węzła `node2`.
3. Patroni automatycznie wybrał `node3` jako nowego lidera.
4. Sprawdzono dostępność połączenia przez PgBouncer.
5. Zweryfikowano obecność rekordu kontrolnego.
6. Uruchomiono ponownie `node2`, który dołączył jako replika.

## Wyniki
- Poprzedni lider: `node2` (port 5434).
- Nowy lider: `node3` (port 5435).
- RTO: 18,063 s.
- Rekord kontrolny `id=35` przetrwał przełączenie.
- Zaobserwowana utrata danych w tym teście: 0 rekordów kontrolnych.
- Po przywróceniu węzła wszystkie trzy instancje działały poprawnie.
- Opóźnienie replikacji po synchronizacji: 0.

## Ocena
Zmierzony RTO spełnia wymaganie maksymalnie 120 sekund.
Rekord kontrolny przetrwał awarię, co potwierdza brak utraty tego zapisu w przeprowadzonym teście.

Nie jest to gwarancja RPO=0. Replikacja PostgreSQL działa asynchronicznie, więc przy innym momencie awarii niezreplikowane transakcje mogą zostać utracone.

## Ograniczenia testu
Wszystkie trzy instancje działają na jednej maszynie WSL. Test sprawdza awarię usługi/węzła PostgreSQL, ale nie odporność na awarię hosta, systemu operacyjnego, dysku ani sieci.
