import SetupCheck from "./components/SetupCheck";

// Temporary page for Phases 1 and 2. Phase 3 replaces it with the storefront.
export default function Home() {
  return (
    <main className="mx-auto max-w-md px-4 py-8">
      <h1 className="text-2xl font-extrabold text-brand">Open Door Bakery</h1>
      <p className="mt-1">Setup check</p>
      <SetupCheck />
    </main>
  );
}
