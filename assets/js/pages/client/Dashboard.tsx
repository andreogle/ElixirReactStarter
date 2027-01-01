import { usePage } from '@inertiajs/react';
import type { TFunction } from 'i18next';
import { useTranslation } from 'react-i18next';
import type { CurrentUser } from '../../types';

export default function Dashboard() {
  const { current_user } = usePage<{ current_user: CurrentUser }>().props;
  const { t } = useTranslation();

  return (
    <div className="max-w-xl space-y-6">
      <header>
        <h1 className="text-2xl font-semibold">{t('dashboard.title')}</h1>
        <p className="text-sm text-gray-600 dark:text-gray-400">
          {t('dashboard.signedInAs')} <span className="font-medium">{current_user.email}</span>
        </p>
      </header>

      <section className="rounded border border-gray-200 p-6 dark:border-gray-800">
        <p className="text-sm text-gray-600 dark:text-gray-400">{t('dashboard.placeholder')}</p>
      </section>
    </div>
  );
}

Dashboard.layout = () => ({
  title: (t: TFunction) => t('dashboard.title'),
});
