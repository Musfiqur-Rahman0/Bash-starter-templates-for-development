#!/usr/bin/env bash
set -e

name="$1"
if [ -z "$name" ]; then
  echo "Usage: mkfront <project-name>"
  exit 1
fi

author="Musfiqur Rahman"
author_link="https://github.com/Musfiqur-Rahman0"

# ask first, so the install can run without waiting for you
PS3="Enter a number: "
echo "Choose a framework:"
select framework in "Next.js (App Router)" "React (Vite)"; do
  [ -n "$framework" ] && break
  echo "Pick a number from the list."
done

echo "Choose an animation library:"
select anim in "GSAP" "Motion" "Lottie (JSON animations)" "None"; do
  [ -n "$anim" ] && break
  echo "Pick a number from the list."
done



# create the project + shadcn
case "$framework" in
    "Next.js"*)
    npx create-next-app@latest "$name" \
      --ts --tailwind --eslint --app --no-src-dir \
      --import-alias "@/*" --use-npm --yes
    cd "$name"
    npx shadcn@latest init -d

    cat > app/page.tsx << EOF
export default function Home() {
  return (
    <main className="flex min-h-screen flex-col items-center justify-center gap-4 p-8">
      <h1 className="text-4xl font-bold tracking-tight">$name</h1>
      <p className="text-muted-foreground">
        Next.js, TypeScript, Tailwind and shadcn/ui are ready.
      </p>
      <p className="text-sm text-muted-foreground">
        Setup by{" "}
        <a
          href="$author_link"
          target="_blank"
          rel="noreferrer"
          className="underline underline-offset-4"
        >
          $author
        </a>
      </p>
    </main>
  );
}
EOF
    ;;
   "React"*)
    npx shadcn@latest init --template vite -d --name "$name"
    cd "$name"

    cat > src/App.tsx << EOF
export default function App() {
  return (
    <main className="flex min-h-screen flex-col items-center justify-center gap-4 p-8">
      <h1 className="text-4xl font-bold tracking-tight">$name</h1>
      <p className="text-muted-foreground">
        React, TypeScript, Tailwind and shadcn/ui are ready.
      </p>
      <p className="text-sm text-muted-foreground">
        Setup by{" "}
        <a
          href="$author_link"
          target="_blank"
          rel="noreferrer"
          className="underline underline-offset-4"
        >
          $author
        </a>
      </p>
    </main>
  );
}
EOF
  ;;
esac
    

# install the animation library you picked
case "$anim" in
  "GSAP")    npm install gsap @gsap/react ;;
  "Motion")  npm install motion ;;
  "Lottie"*) npm install lottie-react ;;
esac