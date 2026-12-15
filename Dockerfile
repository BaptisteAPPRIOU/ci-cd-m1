FROM node:24-slim AS base
RUN apt-get update && apt-get install -y --no-install-recommends openssl \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /app

FROM base AS build
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
# Génère le client Prisma (sans connexion à une base), puis compile vers dist/
RUN npx prisma generate && npm run build

FROM build AS dev
ENV NODE_ENV=development
EXPOSE 3000
CMD ["sh", "-c", "npm run db:deploy && node dist/main"]

FROM base AS prod
ENV NODE_ENV=production
COPY package.json package-lock.json ./

RUN npm ci --omit=dev && npm cache clean --force
COPY --from=build /app/dist ./dist
COPY prisma7.config.ts ./
COPY prisma ./prisma

USER node
EXPOSE 3000
CMD ["node", "dist/main"]
