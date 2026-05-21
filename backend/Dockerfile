FROM node:20-slim
WORKDIR /app
COPY package.json .
RUN npm install --production
COPY src/ ./src/
COPY connection-profiles/ ./connection-profiles/
RUN mkdir -p wallet key-store logs
ENV NODE_ENV=production
EXPOSE 4000
CMD ["node", "src/server.js"]
