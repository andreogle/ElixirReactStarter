import { Form } from '@inertiajs/react';
import type { TFunction } from 'i18next';
import { useTranslation } from 'react-i18next';
import Button from '../../../components/Button';
import Link from '../../../components/Link';
import TextField from '../../../components/TextField';
import { routes } from '../../../routes';

export default function ResendConfirmation() {
  const { t } = useTranslation();

  return (
    <Form action={routes.resendConfirmation()} method="post" disableWhileProcessing className="space-y-4">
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

          <Button type="submit" disabled={processing} className="w-full">
            {t('auth.resendConfirmation.submit')}
          </Button>

          <p className="text-center text-sm">
            <Link href={routes.login()} className="text-primary hover:underline">
              {t('auth.backToLogin')}
            </Link>
          </p>
        </>
      )}
    </Form>
  );
}

ResendConfirmation.layout = () => ({
  title: (t: TFunction) => t('auth.resendConfirmation.title'),
  subtitle: (t: TFunction) => t('auth.resendConfirmation.subtitle'),
});
