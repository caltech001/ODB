"use client";

import { useEffect, useState } from "react";
import { isSupabaseConfigured, supabase } from "@/lib/supabase";

type Product = {
  id: string;
  name: string;
  price: number;
  stock_status: "in_stock" | "low_stock" | "sold_out";
  stock_count: number | null;
};

type Check = { label: string; ok: boolean; detail?: string };

const STATUS_LABEL = {
  in_stock: "In Stock",
  low_stock: "Almost Done",
  sold_out: "Sold Out",
};

async function runChecks() {
  const [products, order, orders] = await Promise.all([
    supabase
      .from("products")
      .select("id, name, price, stock_status, stock_count")
      .order("name"),
    // An empty order is always refused, so this proves the function is there
    // without saving anything.
    supabase.rpc("place_order", {
      p_customer_name: "",
      p_customer_phone: "",
      p_payment_method: "cash_on_pickup",
      p_momo_reference: null,
      p_pickup_time: new Date().toISOString(),
      p_items: [],
    }),
    supabase.from("orders").select("id").limit(1),
  ]);

  const checks: Check[] = [
    {
      label: "The app can read your breads",
      ok: !products.error && products.data.length > 0,
      detail:
        products.error?.message ??
        "No breads found. Run supabase/seed.sql in the SQL Editor.",
    },
    {
      label: "The ordering function is ready",
      ok: order.error?.message === "EMPTY_ORDER",
      detail: order.error?.message ?? "An empty order was accepted.",
    },
    {
      label: "Customers cannot read orders",
      // 42501 is PostgreSQL's "permission denied"
      ok: orders.error?.code === "42501",
      detail: orders.error?.message ?? "The orders table is readable.",
    },
  ];

  return { checks, products: (products.data ?? []) as Product[] };
}

export default function SetupCheck() {
  const [result, setResult] = useState<Awaited<
    ReturnType<typeof runChecks>
  > | null>(null);

  useEffect(() => {
    if (isSupabaseConfigured) runChecks().then(setResult);
  }, []);

  if (!isSupabaseConfigured) {
    return (
      <p className="mt-6 rounded-xl border border-accent bg-white p-4">
        The app is running, but it is not connected to Supabase yet. Copy{" "}
        <code>.env.example</code> to <code>.env.local</code>, fill in your
        project URL and publishable key, then restart <code>npm run dev</code>.
      </p>
    );
  }

  if (!result) return <p className="mt-6">Checking your database…</p>;

  return (
    <>
      <ul className="mt-6 space-y-3">
        {result.checks.map((check) => (
          <li key={check.label} className="rounded-xl bg-white p-4 shadow-sm">
            <span className="font-bold">
              {check.ok ? "✅" : "❌"} {check.label}
            </span>
            {!check.ok && <p className="mt-1 text-sm">{check.detail}</p>}
          </li>
        ))}
      </ul>

      <ul className="mt-6 divide-y divide-charcoal/10">
        {result.products.map((product) => (
          <li key={product.id} className="flex justify-between gap-4 py-3">
            <span>
              {product.name}
              <br />
              GH₵ {Number(product.price).toFixed(2)}
            </span>
            <span className="text-right">
              {STATUS_LABEL[product.stock_status]}
              {product.stock_count !== null && (
                <>
                  <br />
                  {product.stock_count} left
                </>
              )}
            </span>
          </li>
        ))}
      </ul>
    </>
  );
}
