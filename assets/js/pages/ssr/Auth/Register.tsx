import { Form } from '@inertiajs/react';
import type { TFunction } from 'i18next';
import { useTranslation } from 'react-i18next';
import Button from '../../../components/Button';
import Link from '../../../components/Link';
import TextField from '../../../components/TextField';
import { routes } from '../../../routes';

export default function Register() {
  const { t } = useTranslation();

  return (
    <Form action={routes.register()} method="post" disableWhileProcessing className="space-y-4">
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
            autoComplete="new-password"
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
        </>
      )}
    </Form>
  );
}

Register.layout = () => ({
  title: (t: TFunction) => t('auth.register.title'),
});
