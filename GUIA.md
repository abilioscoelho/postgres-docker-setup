# Guia: PostgreSQL em Produção com Docker

Este pacote contém uma configuração pronta para produção. Estrutura de arquivos:

```
postgres-prod/
├── docker-compose.yml
├── .env.example
├── .gitignore
├── backup.sh
├── init-scripts/
│   └── 01-create-app-user.sh
└── backups/            (criado automaticamente)
```

---

## 1. Gere senhas seguras

Nunca use senhas fracas ou previsíveis. Gere senhas aleatórias fortes:

```bash
# Senha do superusuário
openssl rand -base64 32

# Senha do usuário da aplicação (gere outra, diferente)
openssl rand -base64 32
```

Guarde essas senhas em um cofre (Vault, AWS Secrets Manager, Bitwarden, 1Password etc.), não apenas no `.env` do servidor.

## 2. Configure o `.env`

```bash
cp .env.example .env
nano .env   # cole as senhas geradas no passo 1
chmod 600 .env   # apenas o dono do arquivo pode ler
```

**Nunca** commite o `.env` no Git — o `.gitignore` já está configurado para isso.

## 3. Entenda o modelo de usuários

A configuração cria **dois usuários com propósitos distintos**:

| Usuário | Uso | Privilégios |
|---|---|---|
| `POSTGRES_SUPERUSER` | Administração, backups, migrações | Superusuário completo |
| `APP_DB_USER` | Conexão da aplicação (backend) | Apenas SELECT/INSERT/UPDATE/DELETE no schema `public` |

Isso segue o **princípio do menor privilégio**: se a aplicação for comprometida, o invasor não tem acesso de superusuário (não pode criar/apagar bancos, roles, extensões etc).

O script `init-scripts/01-create-app-user.sh` roda automaticamente na primeira subida do container e cria o `APP_DB_USER` com essas permissões restritas.

## 4. Suba o container

```bash
docker compose up -d
```

Acompanhe os logs na primeira inicialização para confirmar que o script de criação de usuário rodou sem erro:

```bash
docker compose logs -f postgres
```

Verifique a saúde do container:

```bash
docker compose ps
docker exec postgres_prod pg_isready -U <POSTGRES_SUPERUSER>
```

## 5. Teste a conexão com o usuário da aplicação

```bash
docker exec -it postgres_prod psql -U <APP_DB_USER> -d <POSTGRES_DB>
```

Confirme que ele **não** consegue fazer operações administrativas (ex: `CREATE DATABASE`) — deve dar erro de permissão, o que é esperado.

## 6. Rede e exposição

O `docker-compose.yml` já publica a porta apenas em `127.0.0.1:5432`, ou seja, **não fica acessível pela internet**. Recomendações adicionais:

- Se o backend roda em outro container, coloque-o na mesma rede Docker (`backend`) e conecte via nome do serviço (`postgres:5432`) — não precisa nem publicar a porta no host nesse caso.
- Se precisar de acesso remoto (ex: um DBA se conectando de fora), use **SSH tunnel** ou **VPN**, nunca abra a porta 5432 diretamente no firewall.
- Configure um firewall (`ufw`, `iptables`, security group da cloud) para bloquear 5432 de qualquer origem externa.

## 7. Backups automáticos

Torne o script executável e agende no `cron` do host:

```bash
chmod +x backup.sh

# Testar manualmente
./backup.sh

# Agendar (crontab -e), backup diário às 3h da manhã
0 3 * * * /caminho/completo/para/postgres-prod/backup.sh >> /var/log/pg_backup.log 2>&1
```

O script já remove backups com mais de 7 dias. Ajuste a retenção conforme sua política. **Importante:** copie os backups para um local fora do servidor (S3, outro storage) — backup que fica só na mesma máquina não protege contra falha de disco.

## 8. Restaurar um backup (quando precisar)

```bash
gunzip -c backups/app_production_20260702_030000.sql.gz | \
  docker exec -i postgres_prod psql -U <POSTGRES_SUPERUSER> -d <POSTGRES_DB>
```

## 9. Recomendações adicionais para produção

- **Fixe a versão da imagem** (`postgres:16.4-alpine`), nunca use `latest` — evita quebras inesperadas em updates.
- **SSL/TLS**: se o tráfego entre app e banco atravessa a rede (não é localhost), habilite SSL no Postgres (`ssl = on` no `postgresql.conf`, com certificado) e force `sslmode=require` na string de conexão da aplicação.
- **Rotação de senha**: troque as senhas periodicamente com `ALTER USER ... WITH PASSWORD '...'` e atualize o cofre de segredos.
- **Monitoramento**: exporte métricas com `postgres_exporter` + Prometheus/Grafana, ou use o serviço de monitoramento da sua cloud.
- **Limites de conexão**: já limitamos o `APP_DB_USER` a 50 conexões simultâneas; ajuste conforme o `max_connections` do servidor e o pool da aplicação (ex: PgBouncer para pooling).
- **Auditoria**: considere a extensão `pgaudit` se precisar de trilha de auditoria detalhada.
- **Ambiente gerenciado**: em produção crítica, avalie também serviços gerenciados (RDS, Cloud SQL) — o Docker aqui é totalmente viável, mas exige que você mesmo cuide de patch de segurança do host, backups e alta disponibilidade.

## 10. Checklist final antes de ir para produção

- [ ] Senhas geradas com `openssl rand`, armazenadas em cofre de segredos
- [ ] `.env` com permissão `600` e fora do controle de versão
- [ ] Usuário da aplicação separado do superusuário, com privilégios mínimos
- [ ] Porta 5432 não exposta publicamente
- [ ] Backup automático configurado e testado (inclusive o processo de restauração!)
- [ ] Versão da imagem fixada
- [ ] Monitoramento e alertas configurados
- [ ] Firewall configurado
