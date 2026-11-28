import { useForm } from '@inertiajs/react';
import { useTranslation } from 'react-i18next';
import Button from '../../../components/Button';
import Link from '../../../components/Link';
import TextField from '../../../components/TextField';
import AuthLayout from '../../../layouts/AuthLayout';
import { routes } from '../../../routes';

export default function ResendConfirmation() {
  const { t } = useTranslation();
  const { data, setData, post, processing, errors } = useForm({
    email: '',
  });

  return (
    <AuthLayout title={t('auth.resendConfirmation.title')} subtitle={t('auth.resendConfirmation.subtitle')}>
      <form
        onSubmit={(e) => {
          e.preventDefault();
          post(routes.resendConfirmation());
        }}
        className="space-y-4"
      >
        <TextField
          label={t('auth.email')}
          type="email"
          autoComplete="email"
          value={data.email}
          onChange={(value) => setData('email', value)}
          required
          error={errors.email}
        />

        <Button type="submit" disabled={processing} className="w-full">
          {t('auth.resendConfirmation.submit')}
        </Button>

        <p className="text-center text-sm">
          <Link href={routes.login()} className="text-primary hover:underline">
            {t('auth.backToLogin')}
          </Link>
        </p>
      </form>
    </AuthLayout>
  );
}
