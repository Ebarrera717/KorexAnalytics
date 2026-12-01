---
name: nextjs
description: Guidelines and best practices for building scalable Next.js applications using the App Router, Server Components, and Server Actions.
---

# Next.js Best Practices & Rules

Use this skill when writing React components, routing layouts, fetching data, or building API endpoints in a Next.js application (specifically for App Router).

## 1. Server Components vs Client Components
* Default to **React Server Components (RSC)** for better performance, smaller bundle sizes, and SEO.
* Only add `'use client'` at the top of files that require interactive features (e.g., `useState`, `useEffect`, event listeners like `onClick`, or browser-only APIs).
* Keep client components leaf-level. Fetch data in Server Components and pass it down as props.

## 2. Data Fetching & Mutations
* Fetch data directly in Server Components using `async/await` and standard `fetch()`. Next.js automatically dedupes duplicate fetch requests.
* Use **Server Actions** (`'use server'`) for data mutations instead of writing raw API routes where possible.
* After a mutation, use `revalidatePath('/path')` or `revalidateTag('tag')` to refresh the cache and update the UI.
* Handle loading states gracefully using `loading.tsx` file boundaries.

## 3. Form Validation & Security
* Always validate input data on the server (inside Server Actions or Route Handlers) using schema validation libraries like `Zod`.
* Never trust client-side validation alone.
* Protect sensitive Server Actions by verifying authentication and user permissions before executing database operations.

## 4. Optimization
* Always use the Next.js `<Image />` component (`next/image`) for automatic image optimization (webp format, responsive sizing, prevention of layout shifts).
* Leverage `next/font` for automatic font hosting and zero layout shift.
* Use dynamic routing (`app/items/[id]/page.tsx`) correctly, and use `generateStaticParams()` to pre-render dynamic paths when data is predictable.

## 5. Directory Structure
* Follow the `app/` router directory structure.
* Keep page-specific UI logic close to the route (e.g., components used only in one page should be in that route's folder or a nested `_components` folder).
