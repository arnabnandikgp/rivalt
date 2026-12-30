import LaneCashBoot

namespace Program.LaneCashGeometry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts bound)
open CollectPoolLocator (Layout)
open LaneCashEvents (first)
open AccountView (dataPtr keyPtr)
open LaneCashEndInput (Order)
open BankWithdrawalLayout (zone)
open LaneCashSerial (fixedRows Input table)
open LaneCashProvisional (Shape)
open LaneCashAttach (Bounds)
variable {s : SvmState} {ctx r layout m b : Ptr} {a : Accounts} {msg : Bytes} {D : Layout}
    {ma pos lane : Ptr} {env : FirmRule.Env} {p len : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {i n : Nat}

structure Sizes (a : Accounts) : Prop where
  shape : Shape a
  lane : a.lane.data.length = 191
  linked : key a.lane 46 = a.position.account.key
  budget : a.budget.data.length = 76
  layout : a.layout.data.length = 64

theorem sizes (ok : bound env a msg = true) : Sizes a := by
  have first := LaneCashProvisional.shape ok
  simp only [bound,LaneCashWire.issued,LaneCashWire.isolated,LaneCashWire.directory,
    FirmWriteRule.records,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq] at ok
  constructor <;> grind

structure Geometry (D : Layout) (ctx ma lane pos b layout r : Ptr) : Prop where
  order : Order ma pos lane b r
  bounds : Bounds D ctx (dataPtr ma) (dataPtr pos) r (keyPtr pos)
  left : (dataPtr pos).toNat+157 ≤ layout.toNat
  right : layout.toNat+64 ≤ r.toNat

theorem geometry (h : Input s p len xs keys) (shape : Sizes (fixedRows s p xs))
    (high : ctx.toNat+472 ≤ 0x400000000) :
    Geometry (zone (table h) keys) ctx (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5)
      (dataPtr (accPtr p xs 6)) (dataPtr (accPtr p xs 7)) (dataPtr (accPtr p xs 8)) := by
  have lo := h.enough
  have span (i n : Nat) (hi : i < xs.length)
      (size : (BankTable.record s p xs i).data.length = n) :
      BankSpan.Bounds (accPtr p xs i) (accPtr p xs (i+1)) n := by
    rw [BankTable.size] at size
    rw [← size]
    exact BankTable.bound (table h) hi
  have m := span 3 1698 (by omega) shape.shape.margin
  have l := span 4 191 (by omega) shape.lane
  have q := span 5 157 (by omega) shape.shape.position
  have b := span 6 76 (by omega) shape.budget
  have d := span 7 64 (by omega) shape.layout
  have r := span 8 124 (by omega) shape.shape.execution
  have below : 0x400000000 ≤ (accPtr p xs 3).toNat := m.base
  have start := m.key
  have lower := m.data
  have ml := (BankSpan.disjoint m l).1
  have lq := (BankSpan.disjoint l q).1
  have qb := (BankSpan.disjoint q b).2
  have bd := (BankSpan.disjoint b d).2
  have dr := (BankSpan.disjoint d r).2
  have ma := (BankSpan.before m).1
  have lk := (BankSpan.before l).1
  have pk := (BankSpan.before q).1
  simp only [Nat.reduceAdd] at ml lq qb bd dr
  exact ⟨⟨by omega,ma,ml,lk,lq,pk,qb,by omega⟩,
    ⟨high,by omega,by omega,pk,by omega,r.limit⟩,by omega,dr⟩

end Program.LaneCashGeometry
