import { useForm } from '@inertiajs/react';
import { useTranslation } from 'react-i18next';
import Button from '../../../components/Button';
import Link from '../../../components/Link';
import TextField from '../../../components/TextField';
import AuthLayout from '../../../layouts/AuthLayout';
import { routes } from '../../../routes';

export default function Login() {
  const { t } = useTranslation();
  const { data, setData, post, processing, errors } = useForm({
    email: '',
    password: '',
  });

  return (
    <AuthLayout title={t('auth.login.title')}>
      <form
        onSubmit={(e) => {
          e.preventDefault();
          post(routes.login());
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

        <TextField
          label={t('auth.password')}
          type="password"
          autoComplete="current-password"
          value={data.password}
          onChange={(value) => setData('password', value)}
          required
          error={errors.password}
        />

        <Button type="submit" disabled={processing} className="w-full">
          {t('auth.login.submit')}
        </Button>

        <div className="flex justify-between text-sm">
          <Link href={routes.register()} className="text-primary hover:underline">
            {t('auth.login.createAccount')}
          </Link>
          <Link href={routes.forgotPassword()} className="text-primary hover:underline">
            {t('auth.login.forgotPassword')}
          </Link>
        </div>

        <p className="text-center text-sm">
          <Link href={routes.resendConfirmation()} className="text-primary hover:underline">
            {t('auth.login.resendConfirmation')}
          </Link>
        </p>
      </form>
    </AuthLayout>
  );
}
