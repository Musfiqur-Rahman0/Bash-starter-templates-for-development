# mkbackend-setup

A bash script that sets up a new **Express + TypeScript + Prisma 7** backend with one command. No more typing `npm init`, installing packages, and creating folders by hand.

## What it does

Running one command will:

- Create the project folder (or use the current folder)
- Run `npm init`, set `"type": "module"`, and add a `dev` script
- Install dependencies: Express, Prisma 7, `pg`, Zod, dotenv, cors, cookie-parser, bcryptjs
- Install dev dependencies: TypeScript, tsx, Biome, and the type packages
- Generate `tsconfig.json`
- Create the folder structure: `src/{routes,modules,middleware,lib,utils,config,db,shared,types}`
- Write starter code: `app.ts`, `server.ts`, config files, error handling, async handler, and response helpers
- Create `.env` and `.gitignore`
- Run `git init`

## Requirements

- **Bash**
  - macOS / Linux: already installed
  - Windows: [Git for Windows](https://git-scm.com/download/win) (Git Bash) or WSL
- **Node.js** (v18 or newer) and **npm**: [nodejs.org](https://nodejs.org)
- **Git**

Check that everything is installed:

```bash
bash --version
node -v
npm -v
git --version
```

## Installation

### 1. Clone the repository

Pick a permanent place for it, because the command will point to this folder.

```bash
git clone https://github.com/Musfiqur-Rahman0/Bash-starter-templates-for-development.git
```

### 2. Add the command

This creates a command named `mkbackend-setup` that works from any folder.

**Git Bash / Linux (bash):**

```bash
echo 'alias mkbackend-setup="bash $HOME/mkbackend-setup/setup-backend.sh"' >> ~/.bashrc
source ~/.bashrc
```

**macOS (zsh):**

```bash
echo 'alias mkbackend-setup="bash $HOME/mkbackend-setup/setup-backend.sh"' >> ~/.zshrc
source ~/.zshrc
```

> Make sure there is no space in `~/.bashrc`. Writing `~/ .bashrc` will fail.

If you cloned somewhere else, replace `$HOME/mkbackend-setup` with your folder path.

### 3. Check it works

Open a new terminal and run:

```bash
mkbackend-setup
```

You should see the usage message:

```
Usage: mkbackend-setup <project-name | .>
```

## Usage

### Create a new project in a new folder

From any folder:

```bash
mkbackend-setup my-api
cd my-api
npm run dev
```

### Create a project in the current folder

```bash
mkdir my-api && cd my-api
mkbackend-setup .
npm run dev
```

Use `.` only in an **empty** folder. The script overwrites files such as `src/app.ts`, `.env`, and `.gitignore`.

### Check that the server runs

Open `http://localhost:5000`. You should see:

```json
{ "ok": true }
```

## Generated structure

```
my-api/
├── prisma/
│   └── schema.prisma
├── src/
│   ├── config/        # env loading and app config
│   ├── db/            # Prisma client
│   ├── lib/
│   ├── middleware/    # asyncHandler, error handler, 404 handler
│   ├── modules/
│   ├── routes/
│   ├── shared/
│   │   ├── errors/    # AppError, normalizeError
│   │   └── utils/     # sendSuccess, sendError
│   ├── types/
│   ├── utils/
│   ├── app.ts
│   └── server.ts
├── .env
├── .gitignore
├── package.json
├── prisma.config.ts
└── tsconfig.json
```

## After setup

1. Open `.env` and fill in `DATABASE_URL`, `JWT_SECRET`, and `FRONTEND_URL`.
2. Add your models to `prisma/schema.prisma`.
3. Generate the client and run your first migration:

```bash
npx prisma generate
npx prisma migrate dev --name init
```

4. Start building in `src/modules` and `src/routes`.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| `mkbackend-setup: command not found` | Open a new terminal, or run `source ~/.bashrc`. Check the alias line exists with `cat ~/.bashrc`. |
| `bad interpreter` or `\r: command not found` | The file has Windows line endings. Run `sed -i 's/\r$//' setup-backend.sh` |
| `No such file or directory` | The path in the alias is wrong. Check that `setup-backend.sh` exists in the cloned folder. |
| `mkdir: cannot create directory: File exists` | A folder with that name already exists. Choose another name or use a fresh folder. |
| `tsconfig.json already exists` | You ran it with `.` in a non-empty folder. Use an empty folder. |
| Script stops halfway | It uses `set -e`, so it stops on the first error. Read the last error message, fix it, and run again in a fresh folder. |

## Updating the script

```bash
cd ~/mkbackend-setup
git pull
```

The alias keeps working, since it points to the same folder.

## Customizing

Open `setup-backend.sh` and edit it:

- Add or remove packages in the `npm install` lines
- Change the starter code between the `cat > file << 'EOF'` and `EOF` lines
- Add new folders to the `mkdir -p` line (no spaces inside the braces)

## License

MIT
