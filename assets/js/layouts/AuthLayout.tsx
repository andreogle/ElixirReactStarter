import { Head } from '@inertiajs/react';
import { useTranslation } from 'react-i18next';
import GuestTopBar from '../components/GuestTopBar';
import type { LayoutText } from '../types';

interface AuthLayoutProps {
  title?: LayoutText;
  subtitle?: LayoutText;
  children: React.ReactNode;
}

export default function AuthLayout({ title, subtitle, children }: AuthLayoutProps) {
  const { t } = useTranslation();
  const resolvedTitle = typeof title === 'function' ? title(t) : (title ?? '');
  const resolvedSubtitle = typeof subtitle === 'function' ? subtitle(t) : subtitle;

  return (
    <>
      <Head title={resolvedTitle} />
      <div className="flex min-h-screen flex-col">
        <GuestTopBar />

        <div className="flex flex-1 items-center justify-center px-4 pb-16">
          <div className="w-full max-w-sm">
            <h1 className="mb-3 text-center text-2xl font-semibold">{resolvedTitle}</h1>
            {resolvedSubtitle ? (
              <p className="mb-8 text-center text-sm text-gray-600 dark:text-gray-400">{resolvedSubtitle}</p>
            ) : null}
            {children}
          </div>
        </div>
      </div>
    </>
  );
}
