import { useForm } from '@inertiajs/react';
import { useTranslation } from 'react-i18next';
import Button from '../../../components/Button';
import Link from '../../../components/Link';
import TextField from '../../../components/TextField';
import AuthLayout from '../../../layouts/AuthLayout';
import { routes } from '../../../routes';

export default function Register() {
  const { t } = useTranslation();
  const { data, setData, post, processing, errors } = useForm({
    email: '',
    password: '',
  });

  return (
    <AuthLayout title={t('auth.register.title')}>
      <form
        onSubmit={(e) => {
          e.preventDefault();
          post(routes.register());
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
          autoComplete="new-password"
          value={data.password}
          onChange={(value) => setData('password', value)}
          required
          minLength={8}
          error={errors.password}
        />

        <Button type="submit" disabled={processing} className="w-full">
          {t('auth.register.submit')}
        </Button>

        <p className="text-center text-sm">
          {t('auth.register.alreadyHaveAccount')}{' '}
          <Link href={routes.login()} className="text-primary hover:underline">
            {t('auth.register.logIn')}
          </Link>
        </p>
      </form>
    </AuthLayout>
  );
}
