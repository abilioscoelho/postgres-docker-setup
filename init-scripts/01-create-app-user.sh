#!/bin/bash
# Este script roda automaticamente na PRIMEIRA inicialização do container
# (o Postgres só executa arquivos em /docker-entrypoint-initdb.d quando
# o volume de dados está vazio).
set -e

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    -- Cria o usuário da aplicação, SEM privilégio de superusuário
    CREATE USER ${APP_DB_USER} WITH PASSWORD '${APP_DB_PASSWORD}';

    -- Revoga acesso público por padrão (princípio do menor privilégio)
    REVOKE ALL ON DATABASE ${APP_DB_NAME} FROM PUBLIC;

    -- Concede apenas o que a aplicação precisa: conectar e usar o schema public
    GRANT CONNECT ON DATABASE ${APP_DB_NAME} TO ${APP_DB_USER};
    GRANT USAGE, CREATE ON SCHEMA public TO ${APP_DB_USER};

    -- Permissões em tabelas futuras e existentes (ajuste conforme necessário)
    ALTER DEFAULT PRIVILEGES IN SCHEMA public
        GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO ${APP_DB_USER};
    ALTER DEFAULT PRIVILEGES IN SCHEMA public
        GRANT USAGE, SELECT ON SEQUENCES TO ${APP_DB_USER};

    GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO ${APP_DB_USER};
    GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO ${APP_DB_USER};

    -- Limita conexões simultâneas do usuário da aplicação (evita esgotar o pool)
    ALTER ROLE ${APP_DB_USER} CONNECTION LIMIT 50;
EOSQL

echo "Usuário de aplicação '${APP_DB_USER}' criado com sucesso."
