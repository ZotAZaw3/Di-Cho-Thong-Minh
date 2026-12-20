FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production

COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY src ./src
COPY scripts ./scripts
COPY db ./db
RUN mkdir -p uploads && chown node:node uploads

USER node
EXPOSE 3000
# Tự áp migration mới (db/migrations) trước khi chạy server, để deploy trên Render không phải
# chạy tay `npm run db:migrate`. Migration lỗi thì container dừng, Render giữ bản đang chạy.
CMD ["sh", "-c", "node scripts/migrate.js && exec node src/server.js"]
