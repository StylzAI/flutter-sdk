import '../config.dart';
import '../flows.dart';
import '../material.dart';
import '../scope.dart';
import '../theme.dart';

/// Opens search. Place it over the app's pages, such as in a `Scaffold`'s `floatingActionButton`.
class StylzSearchButton extends StatelessWidget {
  const StylzSearchButton({super.key});

  @override
  Widget build(BuildContext context) => StylzGate(
        feature: StylzFeature.search,
        builder: (context, sense) {
          final theme = StylzTheme.of(context);
          return MergeSemantics(
            child: Semantics(
              button: true,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: 52,
                  maxWidth: MediaQuery.sizeOf(context).width - 32,
                ),
                child: Material(
                  color: theme.primary,
                  shape: StadiumBorder(side: BorderSide(color: theme.accent, width: 1.5)),
                  elevation: 4,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => StylzSenseScope.read(context)?.openSearch(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.auto_awesome, size: 20, color: theme.onPrimary),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              sense.config?.entryPointLabel ?? 'Ask your stylist…',
                              style: theme.label.copyWith(color: theme.onPrimary),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
