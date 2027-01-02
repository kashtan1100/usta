import 'package:flutter/material.dart';

import '../../data/staff/staff.dart';
import '../../data/staff/staff_people.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/reliability_labels.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/translations.dart';
import '../../models/account.dart';
import '../../models/staff/person.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';
import 'block_form.dart';
import 'bookings_screen.dart';
import 'master_forms.dart';
import 'note_form.dart';
import 'reason_form.dart';
import 'staff_layout.dart';
import 'staff_rows.dart';
import 'team_form.dart';

/// Человек отдельным экраном: из заказа, обращения или с телефона.
class StaffPersonScreen extends StatelessWidget {
  const StaffPersonScreen(this.id, {super.key});

  final int id;

  @override
  Widget build(BuildContext context) => StaffScreen(
    title: context.t('staff.personTitle', {'id': '$id'}),
    child: StaffPersonView(id),
  );
}

/// Человек целиком: кто он, его заказы, блокировки, анкета мастера и журнал.
class StaffPersonView extends StatefulWidget {
  const StaffPersonView(this.id, {super.key});

  final int id;

  @override
  State<StaffPersonView> createState() => _StaffPersonViewState();
}

class _StaffPersonViewState extends State<StaffPersonView> {
  /// Открыты с причиной, видны, пока экран не закрыли.
  List<PersonLogin>? _contacts;

  @override
  Widget build(BuildContext context) => StaffLoader<Person>(
    load: () => loadPerson(widget.id),
    builder: (context, person) => StaffColumns(
      main: [
        _head(person),
        _contactsCard(person),
        _counts(person),
        _block(person),
      ],
      side: [
        if (person.master case final master?) ...[
          _master(person, master),
          if (master.works.isNotEmpty) _works(master),
        ],
        AppTitledCard(
          title: context.t('staff.log.title'),
          children: [
            LogList(person.log),
            AppButton(
              label: context.t('staff.addNote'),
              kind: AppButtonKind.secondary,
              onPressed: () =>
                  showNoteForm(context, isBooking: false, id: person.id),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _head(Person person) {
    final t = context.t;
    final name = t.nameOr(person.name, person.id);
    final isHidden = person.isAvatarHidden;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          AppListRow(
            leading: MasterAvatar.person(
              id: person.id,
              name: name,
              avatar: person.avatar,
              size: 64,
            ),
            title: name,
            subtitle: [
              '№${person.id}',
              t(person.master == null ? 'booking.client' : 'booking.master'),
              t('staff.people.since', {'date': t.staffDay(person.createdAt)}),
            ].join(', '),
          ),
          if (person.staff != null || person.block != null || isHidden)
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                if (person.staff case final role?)
                  AppStatusLabel(t(role.labelKey), tone: AppStatusTone.good),
                if (person.block != null)
                  AppStatusLabel(
                    t('staff.people.isBlocked'),
                    tone: AppStatusTone.bad,
                  ),
                if (isHidden)
                  AppStatusLabel(
                    t('staff.avatar.isHidden'),
                    tone: AppStatusTone.neutral,
                  ),
              ],
            ),
          Wrap(
            spacing: AppSpacing.page,
            children: [
              AppLinkButton(
                label: t('staff.rename.button'),
                onTap: () => showAppFormSheet(
                  context,
                  title: t('staff.rename.button'),
                  builder: (_) => RenameForm(person),
                ),
              ),
              if (person.avatar != null || isHidden)
                AppLinkButton(
                  label: t(
                    isHidden ? 'staff.avatar.show' : 'staff.avatar.hide',
                  ),
                  onTap: () => _avatar(person),
                ),
              if (staff.isAdmin)
                AppLinkButton(
                  label: t(
                    person.staff == null
                        ? 'staff.team.appoint'
                        : 'staff.team.change',
                  ),
                  onTap: () => showAppFormSheet(
                    context,
                    title: t(
                      person.staff == null
                          ? 'staff.team.appoint'
                          : 'staff.team.change',
                    ),
                    builder: (_) => TeamForm(
                      userId: person.id,
                      name: person.name,
                      role: person.staff,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _avatar(Person person) {
    final t = context.t;
    final key = person.isAvatarHidden
        ? 'staff.avatar.show'
        : 'staff.avatar.hide';
    showAppFormSheet(
      context,
      title: t(key),
      builder: (_) => ReasonForm(
        about: t('${key}About'),
        button: t(key),
        send: (reason) async {
          await setAvatarHidden(
            person.id,
            isHidden: !person.isAvatarHidden,
            reason: reason,
          );
          return t('staff.done');
        },
      ),
    );
  }

  /// Телефон и почта скрыты точками, целиком только с причиной.
  Widget _contactsCard(Person person) {
    final t = context.t;
    final contacts = _contacts;
    return AppTitledCard(
      title: t('staff.contacts.title'),
      children: [
        for (final login in contacts ?? person.logins)
          LabeledText(
            t(login.provider.labelKey),
            contacts != null && login.provider == LoginProvider.phone
                ? t.phone(login.display)
                : login.display,
          ),
        if (contacts == null && person.logins.isNotEmpty)
          AppButton(
            label: t('staff.contacts.button'),
            kind: AppButtonKind.secondary,
            icon: AppIcons.phone,
            onPressed: () => showAppFormSheet(
              context,
              title: t('staff.contacts.button'),
              builder: (_) => ReasonForm(
                about: t('staff.private.hint'),
                button: t('staff.private.open'),
                send: (reason) async {
                  final contacts = await openContacts(person.id, reason);
                  if (mounted) setState(() => _contacts = contacts);
                  return t('staff.private.opened');
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _counts(Person person) {
    final t = context.t;
    final counts = person.counts;
    return AppTitledCard(
      title: t('staff.bookings'),
      children: [
        for (final (key, value) in [
          ('asClient', counts.asClient),
          ('asMaster', counts.asMaster),
          ('disputes', counts.disputes),
          ('workProblems', counts.workProblems),
          ('lateCancels', counts.lateCancels),
          ('falseNoShows', counts.falseNoShows),
        ])
          if (value > 0 || key == 'asClient')
            AppAmountRow(label: t('staff.counts.$key'), value: '$value'),
        AppButton(
          label: t('staff.counts.open'),
          kind: AppButtonKind.secondary,
          onPressed: () => openScreen(
            context,
            StaffBookingsScreen(
              person: (id: person.id, name: t.nameOr(person.name, person.id)),
            ),
          ),
        ),
      ],
    );
  }

  /// Блокировка: нынешняя, прошлые и кнопка.
  Widget _block(Person person) {
    final t = context.t;
    final block = person.block;
    final isStaff = person.staff != null;
    return AppTitledCard(
      title: t('staff.block.title'),
      children: [
        if (block != null)
          AppNotice(
            title: block.until == null
                ? t('blocked.forever')
                : t('blocked.until', {'time': t.deadline(block.until!)}),
            text: _blockText(t, block),
            tone: AppStatusTone.bad,
          )
        else if (isStaff)
          Text(t('error.isStaff'), style: context.text.caption)
        else
          Text(t('staff.block.none'), style: context.text.caption),
        for (final old in person.blocks)
          LabeledText(
            [
              t.staffDay(old.at),
              if (old.liftedAt case final at?)
                t('staff.block.lifted', {'date': t.staffDay(at)}),
            ].join(', '),
            _blockText(t, old),
          ),
        if (block != null)
          AppButton(
            label: t('staff.block.lift'),
            kind: AppButtonKind.secondary,
            onPressed: () => showAppFormSheet(
              context,
              title: t('staff.block.lift'),
              builder: (_) => ReasonForm(
                about: t('staff.block.liftAbout'),
                button: t('staff.block.lift'),
                send: (reason) async {
                  await unblockPerson(person.id, reason);
                  return t('staff.block.liftDone');
                },
              ),
            ),
          ),
        if (!isStaff)
          AppButton(
            label: t(
              block == null ? 'staff.block.button' : 'staff.block.change',
            ),
            kind: AppButtonKind.danger,
            onPressed: () => showAppFormSheet(
              context,
              title: t('staff.block.button'),
              builder: (_) => BlockForm(person),
            ),
          ),
      ],
    );
  }

  String _blockText(Translations t, PersonBlock block) => [
    block.reason,
    if (block.note.isNotEmpty) '${t('staff.block.noteLabel')}: ${block.note}',
    if (block.by case final by?) t.nameOr(by.name, by.id),
  ].join('\n');

  Widget _master(Person person, PersonMaster master) {
    final t = context.t;
    final rating = master.rating;
    final paused = master.pausedUntil;
    return AppTitledCard(
      title: t('masterForm.title'),
      children: [
        LabeledText(t('field.fullName'), master.fullName),
        LabeledText(
          t('field.trade'),
          [
            for (final trade in master.trades) t(trade.labelKey),
            if (master.otherTrade) t('common.other'),
          ].join(', '),
        ),
        LabeledText(t('field.district'), master.districts),
        if (master.about.isNotEmpty)
          LabeledText(t('profile.about'), master.about),
        AppAmountRow(
          label: t('field.priceFrom'),
          value: t.number(master.priceFrom),
        ),
        AppAmountRow(
          label: t('staff.master.rating'),
          hint: t('common.reviews', {'count': master.reviews}),
          value: rating == null ? '—' : t.rating(rating),
        ),
        AppAmountRow(
          label: t('staff.master.level'),
          hint: paused == null
              ? null
              : t('reliability.pausedUntil', {'time': t.deadline(paused)}),
          value: t.reliabilityLevel(master.level),
        ),
        AppButton(
          label: t('staff.master.edit'),
          kind: AppButtonKind.secondary,
          onPressed: () => showAppFormSheet(
            context,
            title: t('staff.master.edit'),
            builder: (_) => MasterEditForm(person.id, master),
          ),
        ),
        if (paused != null)
          AppButton(
            label: t('staff.master.unpause'),
            kind: AppButtonKind.secondary,
            onPressed: () => showAppFormSheet(
              context,
              title: t('staff.master.unpause'),
              builder: (_) => ReasonForm(
                about: t('staff.master.unpauseAbout'),
                button: t('staff.master.unpause'),
                send: (reason) async {
                  await unpauseMaster(person.id, reason);
                  return t('staff.done');
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _works(PersonMaster master) {
    final t = context.t;
    return AppTitledCard(
      title: t('staff.master.works'),
      children: [for (final work in master.works) _work(work)],
    );
  }

  Widget _work(Work work) {
    final t = context.t;
    final key = work.hidden ? 'staff.work.show' : 'staff.work.hide';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xxs,
      children: [
        AppListRow(
          leading: SizedBox(width: 64, child: AppImage(work.image, height: 64)),
          title: work.title,
          subtitle: [
            work.category,
            t.sum(work.price),
            if (work.hidden) t('staff.hidden'),
          ].join(', '),
        ),
        Wrap(
          spacing: AppSpacing.page,
          children: [
            AppLinkButton(
              label: t('staff.edit'),
              onTap: () => showAppFormSheet(
                context,
                title: t('staff.work.edit'),
                builder: (_) => WorkEditForm(work),
              ),
            ),
            AppLinkButton(
              label: t(key),
              onTap: () => showAppFormSheet(
                context,
                title: t(key),
                builder: (_) => ReasonForm(
                  about: t('${key}About', {'title': work.title}),
                  button: t(key),
                  send: (reason) async {
                    await setWorkHidden(
                      work.id!,
                      isHidden: !work.hidden,
                      reason: reason,
                    );
                    return t('staff.done');
                  },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
