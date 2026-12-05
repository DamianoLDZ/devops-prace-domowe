# Lekcja 20 – Ansible

## Zadanie 1 – Hardening serwera

**Cel:** automatyzacja podstawowego zabezpieczenia serwera Ubuntu przy użyciu Ansible.

### Pliki

- `hardening.yml` – playbook odpowiedzialny za konfigurację serwera.
- `inventory.ini` – inwentarz serwerów.

### Zakres konfiguracji

Playbook obejmuje:

- instalację podstawowych pakietów:
  - vim,
  - curl,
  - sudo,
  - openssh-server,
  - unattended-upgrades;
- ustawienie strefy czasowej `Europe/Warsaw`;
- utworzenie użytkownika administracyjnego `damian`;
- dodanie klucza publicznego SSH użytkownika;
- wyłączenie logowania SSH użytkownika root;
- wyłączenie uwierzytelniania hasłem SSH;
- ustawienie `MaxAuthTries` na `3`;
- konfigurację automatycznych aktualizacji bezpieczeństwa;
- przeładowanie usługi SSH po zmianie konfiguracji.

### Uruchomienie

```bash
ansible-playbook -i inventory.ini hardening.yml
```


## Zadanie 2 – Inwentarz trzech środowisk

**Cel:** obsługa środowisk `dev`, `staging` i `prod` przy użyciu jednego playbooka, bez rozgałęziania logiki według środowiska.

### Struktura plików

```text
inventory/
├── hosts.ini
└── group_vars/
    ├── dev/
    │   └── main.yml
    ├── staging/
    │   └── main.yml
    └── prod/
        └── main.yml

site.yml
templates/
└── app.conf.j2
```

### Inwentarz

Każde środowisko ma dwie grupy podrzędne:

- `web` – serwery aplikacyjne;
- `db` – serwery bazodanowe.

Grupy nadrzędne:

- `dev`,
- `staging`,
- `prod`.

### Zmienne środowiskowe

| Środowisko | app_workers | log_level | app_domain |
|---|---:|---|---|
| dev | 2 | debug | dev.example.local |
| staging | 4 | info | staging.example.local |
| prod | 8 | warning | example.com |

Wartości są przechowywane oddzielnie w plikach `group_vars`, dzięki czemu playbook nie musi znać nazw środowisk.

### Szablon konfiguracji

Plik `templates/app.conf.j2` wykorzystuje trzy zmienne:

```jinja2
# Application configuration

workers = {{ app_workers }}
log_level = {{ log_level }}
domain = {{ app_domain }}
```

### Playbook

Plik `site.yml` wykorzystuje moduł `ansible.builtin.template` do generowania osobnego pliku konfiguracyjnego dla każdego hosta.

Pliki wynikowe są zapisywane w `/tmp/` pod nazwą odpowiadającą nazwie hosta.

### Uruchomienie

```bash
# DEV
ansible-playbook -i inventory/hosts.ini site.yml --limit dev

# STAGING
ansible-playbook -i inventory/hosts.ini site.yml --limit staging

# PROD
ansible-playbook -i inventory/hosts.ini site.yml
