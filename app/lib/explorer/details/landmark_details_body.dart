import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../waypoints/waypoint_media.dart';

import '../descriptors/detail_data.dart';
import '../descriptors/detail_section.dart';
import '../descriptors/landmark_type_descriptor.dart';
import 'landmark_description.dart';
import 'landmark_photo.dart';
import 'landmark_details_section.dart';

/// Шапка дескриптора (если есть) и секции детализации.
class LandmarkDetailsBody extends StatelessWidget {
  const LandmarkDetailsBody({
    super.key,
    required this.descriptor,
    required this.data,
    required this.onMore,
    this.imported = false,
  });

  final LandmarkTypeDescriptor descriptor;
  final LandmarkDetailsData data;

  /// ⋮ у заголовка секции.
  final VoidCallback onMore;
  final bool imported;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final metadata = data.object?.userMetadata;
    final photo = metadata?.waypointPhoto;
    final audio = metadata?.waypointAudio;
    final description = landmarkDescription(metadata?.description);
    final fields = landmarkSourceFields(metadata?.entries['kml_properties']);
    final header = descriptor.buildDetailsHeader?.call(context, data);
    final information = <Widget>[
      if (description != null || metadata?.comment != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (description != null) SelectableText(description),
              if (metadata?.comment case final comment? when comment != description) SelectableText(comment),
            ],
          ),
        ),
    ];
    final attachments = <Widget>[
      if (photo != null && !imported)
        ListTile(
          leading: const Icon(Icons.photo_outlined),
          title: Text(t.longPressPhoto),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showWaypointPhoto(context, photo),
        ),
      if (audio != null && audio.isNotEmpty)
        ListTile(
          leading: const Icon(Icons.mic_none_outlined),
          title: Text(t.longPressAudio),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showWaypointAudio(context, audio),
        ),
      for (final field in fields.entries)
        ListTile(dense: true, title: Text(field.key), subtitle: SelectableText(field.value)),
    ];
    final sections = descriptor.buildDetailsSections(context, data);
    Widget detail(DetailSection section) => LandmarkDetailsSection(
      key: ValueKey('${data.item.path}:${section.title}'),
      section: section,
      data: data,
      onMore: onMore,
    );
    return SingleChildScrollView(
      key: const Key('details_body'),
      padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom + 88),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          if (imported) ...[
            for (final section in sections.where(
              (section) => section.title != 'ФАЙЛ' && section.title != 'АВТОР И ВРЕМЯ',
            ))
              detail(section),
            if (information.isNotEmpty || attachments.isNotEmpty)
              detail(
                DetailSection(
                  title: 'ИНФОРМАЦИЯ',
                  customBody: (_, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [...information, ...attachments],
                  ),
                ),
              ),
            if (photo != null && photo.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: InkWell(
                  onTap: () => openWaypointPhoto(context, photo),
                  child: LandmarkPhoto(bytes: photo, width: double.infinity),
                ),
              ),
            for (final section in sections.where((section) => section.title == 'АВТОР И ВРЕМЯ')) detail(section),
            for (final section in sections.where((section) => section.title == 'ФАЙЛ'))
              detail(DetailSection(title: section.title, initiallyExpanded: false, fields: section.fields)),
          ] else ...[
            ...information,
            ...attachments,
            for (final section in sections) detail(section),
          ],
        ],
      ),
    );
  }
}
