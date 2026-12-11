// ASKS — One typed line of a sale (Step 3)

class SaleItemInput {
  final String name;
  final double quantity;
  final String unit; // 'kg' | 'bottle' | 'pack' | 'piece'
  final int unitPricePaisa;

  const SaleItemInput({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.unitPricePaisa,
  });

  int get lineTotalPaisa => (quantity * unitPricePaisa).round();
}
