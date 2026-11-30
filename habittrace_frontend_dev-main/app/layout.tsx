import type { Metadata, Viewport } from "next";
import "./globals.css";
import { AuthProvider } from "./providers";
import { ToastProvider } from "@/components/ui/toast";
import ServiceWorkerRegistration from "@/components/pwa/service-worker-registration";

export const metadata: Metadata = {
  title: "HabitTrace",
  description: "Habit tracking with ML-powered success prediction",
  applicationName: "HabitTrace",
  manifest: "/manifest.webmanifest",
  appleWebApp: {
    capable: true,
    statusBarStyle: "black-translucent",
    title: "HabitTrace",
  },
  formatDetection: {
    telephone: false,
  },
  icons: {
    icon: [
      { url: "/icons/habittrace-icon.svg", type: "image/svg+xml" },
      { url: "/icons/habittrace-192.png", sizes: "192x192", type: "image/png" },
      { url: "/icons/habittrace-512.png", sizes: "512x512", type: "image/png" },
    ],
    apple: [
      { url: "/icons/habittrace-icon.svg", type: "image/svg+xml" },
      { url: "/icons/habittrace-180.png", sizes: "180x180", type: "image/png" },
    ],
  },
};

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  viewportFit: "cover",
  themeColor: "#0f172a",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en">
      <body className="antialiased">
        <ToastProvider>
          <AuthProvider>
            {children}
          </AuthProvider>
        </ToastProvider>
        <ServiceWorkerRegistration />
      </body>
    </html>
  );
}
