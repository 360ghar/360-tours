import { useState, useEffect, useRef } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  Video,
  MapPinned,
  DraftingCompass,
  Upload,
  ArrowLeft,
  Sparkles,
  Smartphone,
} from 'lucide-react';
import {
  Card,
  CardContent,
  CardHeader,
  CardTitle,
  CardDescription,
  Button,
  Input,
} from '@/components/ui';
import { toursApi } from '@/api';
import { tourSchema } from '@/utils/validation';
import type { TourFormData } from '@/utils/validation';
import { useToast } from '@/hooks/useToast';
import { ROUTES, QUERY_KEYS, DEFAULT_TOUR_SETTINGS } from '@/constants';
import { cn } from '@/utils';
import { resolveTourSettings } from '@/utils/tourSettings';
import { parsePropertyId, PROPERTY_ID_PARAM } from '@/utils/appLinks';
import { PanoUploadList } from '@/components/features/PanoUploadList';
import type { Tour } from '@/types';
import { WorldBuilder } from '@/components/features/WorldBuilder';
import type { BuildMode } from '@/lib/tourBuild';
import { AITourWizard } from '@/components/features';

import { useAuthStore } from '@/stores';
import { accountSignal } from '@/lib/accountStorage';

export function TourCreatePage() {
  const userId = useAuthStore(s => s.user?.id);
  return <DraftPage key={userId} />;
}
function DraftPage() {
  const owner = accountSignal();
  const navigate = useNavigate();
  // The backend fallback page of the "Create 360 tour" link opens
  // /tours/create?property_id={id}. Use the id for capture and for manual uploads.
  const [searchParams] = useSearchParams();
  const propertyId = parsePropertyId(searchParams.get(PROPERTY_ID_PARAM));
  const queryClient = useQueryClient();
  const { toast } = useToast();
  const attempt = useRef<{ body: string; key: string } | null>(null);
  const [mode, setMode] = useState<Exclude<BuildMode, 'atlas'> | 'upload'>('upload');
  const [step, setStep] = useState<'choose' | 'info' | 'upload'>('choose');
  const [createdTour, setCreatedTour] = useState<Tour | null>(null);
  const worlds = useQuery({
    queryKey: [QUERY_KEYS.TOUR_WORLDS, createdTour?.id],
    queryFn: () => toursApi.getWorlds(createdTour!.id),
    enabled: mode === 'upload' && step === 'upload' && !!createdTour,
  });
  const [showAIWizard, setShowAIWizard] = useState(false);

  const {
    register,
    handleSubmit,
    reset,
    formState: { errors },
  } = useForm<TourFormData>({
    resolver: zodResolver(tourSchema),
    defaultValues: {
      title: '',
      description: '',
      visibility: 'private',
      settings: DEFAULT_TOUR_SETTINGS,
    },
  });

  // Pre-fill the form with createdTour data when returning to the info step
  // so the user can edit their previously entered info.
  useEffect(() => {
    if (createdTour && step === 'info') {
      reset({
        title: createdTour.title,
        description: createdTour.description ?? '',
        visibility: createdTour.visibility,
        settings: resolveTourSettings(createdTour.settings),
      });
    }
  }, [createdTour, step, reset]);

  // Create tour mutation
  const createMutation = useMutation({
    mutationFn: async (data: TourFormData) => {
      const payload = mode === 'upload' ? data : { ...data, source_mode: mode };
      const body = JSON.stringify(payload);
      if (attempt.current?.body !== body) attempt.current = { body, key: crypto.randomUUID() };
      const tour = await toursApi.createTour(payload, attempt.current.key);
      owner.throwIfAborted();
      if (propertyId != null) {
        try {
          const link = await toursApi.setTourProperty(tour.id, propertyId);
          owner.throwIfAborted();
          if (link.tour_id !== tour.id || link.property_id !== propertyId)
            throw Error('Link changed.');
          return { ...tour, property_id: link.property_id };
        } catch {
          owner.throwIfAborted();
          toast('warning', 'Draft saved. Link the property again in tour settings.');
        }
      }
      return tour;
    },
    onSuccess: tour => {
      if (owner.aborted) return;
      setCreatedTour(tour);
      setStep('upload');
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.TOURS] });
    },
  });

  // Update tour mutation - used when the user goes back to edit info after
  // the tour has already been created.
  const updateTourMutation = useMutation({
    mutationFn: (data: TourFormData) => toursApi.updateTour(createdTour!.id, data),
    onSuccess: tour => {
      if (owner.aborted) return;
      setCreatedTour(tour);
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.TOUR, createdTour!.id] });
      setStep('upload');
    },
  });

  const formError = createMutation.error || updateTourMutation.error;
  const onSubmit = async (data: TourFormData) => {
    try {
      if (createdTour) {
        await updateTourMutation.mutateAsync(data);
      } else {
        await createMutation.mutateAsync(data);
      }
    } catch {
      // Mutation errors are rendered inline below the form.
    }
  };

  const handleAIComplete = (tourId: string) => {
    queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.TOURS] });
    queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.TOUR, tourId] });
    navigate(`/tours/${tourId}/edit`);
  };

  return (
    <div
      className={cn(
        'animate-fade-in mx-auto space-y-6',
        step === 'choose' ? 'max-w-5xl' : 'max-w-2xl'
      )}
    >
      {/* Header */}
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div className="flex items-center gap-4">
          <Button
            variant="ghost"
            size="icon"
            aria-label="Back to tours"
            onClick={() => navigate(ROUTES.TOURS)}
          >
            <ArrowLeft className="h-5 w-5" />
          </Button>
          <div>
            <h1 className="text-2xl font-bold text-[var(--color-text-primary)]">Create New Tour</h1>
            <p className="text-[var(--color-text-muted)]">
              {step === 'choose' && 'Choose how to add content'}
              {step === 'info' && 'Step 1: Tour Information'}
              {step === 'upload' &&
                (mode === 'upload' ? 'Step 2: Upload Scenes' : 'Step 2: Build your tour')}
            </p>
          </div>
        </div>
        {step !== 'choose' && (
          <Button
            variant="outline"
            className="w-full sm:w-auto"
            onClick={() => setShowAIWizard(true)}
          >
            <Sparkles className="h-4 w-4" />
            Build with AI
          </Button>
        )}
      </div>

      {/* Path selection */}
      {step === 'choose' && (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          <button
            type="button"
            aria-label="Capture with the app"
            onClick={() =>
              navigate(
                propertyId === null
                  ? ROUTES.TOUR_CAPTURE
                  : `${ROUTES.TOUR_CAPTURE}?${PROPERTY_ID_PARAM}=${propertyId}`
              )
            }
            className="group flex flex-col items-start rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-5 text-left transition hover:border-[var(--color-primary-400)] hover:shadow-md focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--color-primary-500)]"
          >
            <div className="mb-3 flex h-10 w-10 items-center justify-center rounded-lg bg-[var(--color-primary-50)] text-[var(--color-primary-600)] group-hover:bg-[var(--color-primary-100)]">
              <Smartphone className="h-5 w-5" />
            </div>
            <h2 className="font-semibold text-[var(--color-text-primary)]">Capture with the app</h2>
            <p className="mt-1 text-sm text-[var(--color-text-muted)]">
              Use the 360 Tours app on your phone. It guides each shot and uploads the photos.
            </p>
          </button>

          <section
            aria-labelledby="upload-heading"
            className="flex flex-col rounded-xl border border-[var(--color-border)] bg-[var(--color-surface)] p-5"
          >
            <div className="mb-3 flex h-10 w-10 items-center justify-center rounded-lg bg-[var(--color-primary-50)] text-[var(--color-primary-600)]">
              <Upload className="h-5 w-5" />
            </div>
            <h2 id="upload-heading" className="font-semibold text-[var(--color-text-primary)]">
              Upload 360 photos
            </h2>
            <p className="mt-1 mb-4 flex-1 text-sm text-[var(--color-text-secondary)]">
              Add one panorama per room. Let AI link rooms or place links yourself.
            </p>
            <div className="flex flex-wrap gap-2">
              <Button className="min-h-11 flex-1 px-3" onClick={() => setShowAIWizard(true)}>
                <Sparkles />
                Build with AI
              </Button>
              <Button
                className="min-h-11 flex-1 px-3"
                variant="outline"
                onClick={() => {
                  setMode('upload');
                  setStep('info');
                }}
              >
                Upload only
              </Button>
            </div>
          </section>

          {[
            {
              id: 'video',
              icon: Video,
              name: 'Video',
              detail: 'Turn a walkthrough video into a tour.',
            },
            {
              id: 'plan',
              icon: DraftingCompass,
              name: 'Floor plan',
              detail: 'Preview rooms from a floor plan.',
            },
            {
              id: 'building',
              icon: MapPinned,
              name: 'Map/building',
              detail: 'Show the building and its surroundings on a map.',
            },
          ].map(({ id, icon: Icon, name, detail }) => (
            <section
              key={id}
              aria-labelledby={id + '-heading'}
              className="rounded-xl border border-[var(--color-border)] p-5"
            >
              <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
                <div className="flex h-10 w-10 items-center justify-center rounded-lg bg-[var(--color-surface)] text-[var(--color-text-secondary)]">
                  <Icon className="h-5 w-5" />
                </div>
                <Button
                  type="button"
                  variant="outline"
                  aria-label={'Create from ' + name}
                  onClick={() => {
                    setMode(id === 'video' ? 'video' : id === 'plan' ? 'floor_plan' : 'map');
                    setStep('info');
                  }}
                >
                  Start
                </Button>
              </div>
              <h2 id={id + '-heading'} className="font-semibold text-[var(--color-text-primary)]">
                {name}
              </h2>
              <p className="mt-1 text-sm text-[var(--color-text-secondary)]">{detail}</p>
            </section>
          ))}
        </div>
      )}

      {/* Step 1: Tour Info */}
      {step === 'info' && (
        <Card>
          <CardHeader>
            <CardTitle>Tour Information</CardTitle>
            <CardDescription>Enter the basic information for your virtual tour</CardDescription>
          </CardHeader>
          <CardContent>
            <form onSubmit={handleSubmit(onSubmit)} className="space-y-6">
              {formError && (
                <div
                  role="alert"
                  className="rounded-lg border border-[var(--color-error-200)] bg-[var(--color-error-50)] p-3 text-sm text-[var(--color-error-700)]"
                >
                  {formError instanceof Error
                    ? formError.message
                    : 'Tour information could not be saved.'}
                </div>
              )}

              <Input
                label="Tour Title"
                {...register('title')}
                placeholder="e.g., Modern Downtown Apartment"
                error={errors.title?.message}
              />

              <div className="w-full">
                <label
                  htmlFor="tour-description"
                  className="mb-1.5 block text-sm font-medium text-[var(--color-text-primary)]"
                >
                  Description
                </label>
                <textarea
                  {...register('description')}
                  id="tour-description"
                  placeholder="Describe your virtual tour..."
                  rows={4}
                  aria-invalid={!!errors.description}
                  aria-describedby={errors.description ? 'tour-description-error' : undefined}
                  className="flex w-full rounded-lg border border-[var(--color-border)] bg-[var(--color-background)] px-3 py-2 text-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--color-primary-500)]"
                />
                {errors.description && (
                  <p
                    id="tour-description-error"
                    className="mt-1.5 text-sm text-[var(--color-error-500)]"
                  >
                    {errors.description.message}
                  </p>
                )}
              </div>

              <div className="flex items-center justify-end gap-4">
                <Button
                  type="button"
                  variant="outline"
                  onClick={() => setStep(createdTour ? 'upload' : 'choose')}
                >
                  Back
                </Button>
                <Button
                  type="submit"
                  isLoading={createMutation.isPending || updateTourMutation.isPending}
                >
                  {createdTour ? 'Save & Return to Upload' : 'Continue to Upload'}
                </Button>
              </div>
            </form>
          </CardContent>
        </Card>
      )}

      {/* Step 2: Upload */}
      {createdTour && mode === 'upload' && (
        <Card hidden={step !== 'upload'}>
          <CardHeader>
            <CardTitle>Upload 360° Images</CardTitle>
            <CardDescription>Each photo adds one room to your draft.</CardDescription>
          </CardHeader>
          <CardContent>
            <PanoUploadList
              key={createdTour.id}
              tourId={createdTour.id}
              readyWorld={worlds.isSuccess && worlds.data.some(w => w.status === 'ready')}
              onBack={() => setStep('info')}
              onContinue={() => navigate(`/tours/${createdTour.id}/edit`)}
            />
          </CardContent>
        </Card>
      )}

      {createdTour && mode !== 'upload' && step === 'upload' && (
        <Card>
          <CardContent className="p-6">
            <WorldBuilder
              tour={createdTour.id}
              propertyId={createdTour.property_id}
              mode={mode}
              onDone={() => navigate('/tours/' + createdTour.id)}
            />
          </CardContent>
        </Card>
      )}
      <AITourWizard
        propertyId={propertyId}
        open={showAIWizard}
        onOpenChange={setShowAIWizard}
        onComplete={handleAIComplete}
      />
    </div>
  );
}
