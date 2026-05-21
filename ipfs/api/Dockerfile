FROM node:20-alpine
WORKDIR /app
COPY package.json .
RUN npm install --production
COPY health-server.js .
EXPOSE 3100
CMD ["node", "health-server.js"]
