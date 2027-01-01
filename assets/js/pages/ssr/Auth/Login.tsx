import { Form } from '@inertiajs/react';
import type { TFunction } from 'i18next';
import { useTranslation } from 'react-i18next';
import Button from '../../../components/Button';
import Link from '../../../components/Link';
import TextField from '../../../components/TextField';
import { routes } from '../../../routes';

export default function Login() {
  const { t } = useTranslation();

  return (
    <Form action={routes.login()} method="post" disableWhileProcessing className="space-y-4">
      {({ errors, processing }) => (
        <>
          <TextField
            label={t('auth.email')}
            name="email"
            type="email"
            autoComplete="email"
            required
            error={errors.email}
          />

          <TextField
            label={t('auth.password')}
            name="password"
            type="password"
            autoComplete="current-password"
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
        </>
      )}
    </Form>
  );
}

Login.layout = () => ({
  title: (t: TFunction) => t('auth.login.title'),
});
