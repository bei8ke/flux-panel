# 多阶段构建 - 构建阶段
FROM node:20.19.0 AS builder

WORKDIR /app

COPY package*.json ./
# 上游 ^ 范围依赖会漂移：@heroui/accordion 新版要求 @heroui/theme >=2.4.24，
# 而 package.json 锁的是 2.4.19，npm install 会 ERESOLVE 失败。
# 用 --legacy-peer-deps 只放宽 peer 校验，不改任何源码/依赖版本声明。
RUN npm install --legacy-peer-deps

COPY . .
RUN npm run build

# 生产阶段
FROM nginx:stable-alpine AS production-stage

COPY nginx.conf /etc/nginx/nginx.conf

COPY --from=builder /app/dist /usr/share/nginx/html

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"] 