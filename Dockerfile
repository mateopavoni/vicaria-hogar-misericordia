# API del proyecto Vicaria, construida desde la raiz del monorepo.
# Contexto esperado: la raiz del repositorio (docker build -f Dockerfile .).
# El compose de raiz lo usa con context: . y dockerfile: Dockerfile.
# El Dockerfile de backend/ se mantiene para el flujo local dentro de backend/.

FROM mcr.microsoft.com/dotnet/sdk:9.0 AS build
WORKDIR /src

COPY backend/ .
RUN dotnet restore Vicaria.sln
RUN dotnet publish src/Vicaria.Api/Vicaria.Api.csproj -c Release -o /app/publish --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:9.0 AS final
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends fonts-liberation && rm -rf /var/lib/apt/lists/*
COPY --from=build /app/publish .

ENV ASPNETCORE_URLS=http://+:5000
EXPOSE 5000

ENTRYPOINT ["dotnet", "Vicaria.Api.dll"]
