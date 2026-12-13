import dotenv from "dotenv";
import path from "node:path";

// Priority: process env (cloud) > backend/.env > repository root .env
dotenv.config({ path: path.resolve(__dirname, "..", "..", ".env") });
dotenv.config({ path: path.resolve(__dirname, "..", "..", "..", ".env") });
