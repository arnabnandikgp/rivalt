import ReceiptMaterialData
import ReceiptFinalEvent

namespace Program.ReceiptMaterialEventInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open ReceiptMaterialRule
open ReceiptMaterialWire (Slots)
open AccountView (keyPtr dataPtr)
open ReceiptFinalHistorical (atoms)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath (val)
open WideDivide (pack)
open FundBuffer (Source)
variable {s : SvmState} {b : Bundle} {q : Slots} {qty wt cash x : Pair}

structure Sources (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  ip : Address.Stored s (keyPtr q.ip) b.ip.raw.account.key
  r : Address.Stored s (keyPtr q.r) b.r.raw.account.key
  receipt : Source s (dataPtr q.r) b.r.raw.data
  record : Source s (dataPtr q.ex) (recordImage b)
  progress : Source s (dataPtr q.g) (progressImage b)

structure Args (b : Bundle) (qty wt cash x : Pair) : Prop where
  quantity : val qty = pack (lots b)
  low : qty.lo.toNat = atoms b.ip 57
  weight : val wt = pack (cost b)
  funds : val cash = funded b
  paid : val (ReceiptMaterialPlan.credit x) = credit b
  debt : val (ReceiptMaterialPlan.cancelled x) = cancelled b
  change : val x.neg = pack (-value b)
  refund : val (ReceiptMaterialPlan.credit x).neg = pack (-(credit b : Int))
  loss : val (ReceiptMaterialPlan.cancelled x).neg = pack (-(cancelled b : Int))

end Program.ReceiptMaterialEventInput
