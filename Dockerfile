# Un seul Dockerfile, deux images, choisies avec --target :
#   docker build --target dev  -t ci-cd-m1:dev  .   -> branche main
#   docker build --target prod -t ci-cd-m1:prod .   -> tags Git

# -----------------------------------------------------------------------------
# base : Node 24 (version du README) sur Debian slim.
# OpenSSL est nécessaire aux migrations Prisma.
# -----------------------------------------------------------------------------
FROM node:24-slim AS base
RUN apt-get update && apt-get install -y --no-install-recommends openssl \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /app

# -----------------------------------------------------------------------------
# build : installe toutes les dépendances puis compile l'application.
# package*.json est copié avant le code : tant qu'il ne change pas, Docker
# réutilise le npm ci en cache, même si le code a changé.
# -----------------------------------------------------------------------------
FROM base AS build
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
# prisma generate ne se connecte à aucune base, mais la config Prisma lit
# DATABASE_URL : on lui donne une URL factice, utilisée uniquement ici.
RUN DATABASE_URL="postgresql://build:build@localhost:5432/build" npx prisma generate \
 && npm run build

# -----------------------------------------------------------------------------
# dev : reprend tout l'atelier de build (sources, outils de dev).
# Au démarrage : applique les migrations, puis lance l'API.
# -----------------------------------------------------------------------------
FROM build AS dev
ENV NODE_ENV=development
EXPOSE 3000
CMD ["sh", "-c", "npm run db:deploy && node dist/main"]

# -----------------------------------------------------------------------------
# prod : repart d'une base propre avec le strict nécessaire :
# dépendances de prod, code compilé, schéma et migrations Prisma.
# Les migrations ne sont pas automatiques : `npm run db:deploy`.
# -----------------------------------------------------------------------------
FROM base AS prod
ENV NODE_ENV=production
COPY package.json package-lock.json ./
# npm garde une copie des paquets téléchargés (~170 Mo), inutile ici.
# Le nettoyage doit être dans le même RUN, sinon la copie reste dans l'image.
RUN npm ci --omit=dev && npm cache clean --force
COPY --from=build /app/dist ./dist
COPY prisma7.config.ts ./
COPY prisma ./prisma
# Les fichiers appartiennent à root : l'utilisateur node peut les lire
# et lancer l'API, mais pas les modifier.
USER node
EXPOSE 3000
CMD ["node", "dist/main"]
