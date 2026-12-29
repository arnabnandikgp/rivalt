import BankReleaseSigned

namespace Program.BankReleasePreserved
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseWitness
open BankReleaseSigned (Service Receipt)
open Portfolio (due)
open ReleaseBranch (Mode)
open scoped Classical
variable {left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {mode : ReleaseBranch.Mode} {change : Venue.Tick.Change} {out : Cross.Stage}
    {seq rev : Ptr} {cashOut raw : Raw}

variable {ptr jptr : Ptr} {name : Key}

def touched (mode : Mode) (key : Key) : Prop :=
  match mode with
  | .inactive => False
  | .indexed a b _ => key = a.raw.account.key ∨ key = b.raw.account.key

def writes (keys : Nat → Key) (addr : RiskWire.Keys) (v : Portfolio.Row) (mode : Mode) (i : Nat) :=
  i = 2 ∨ i = 3 ∨ i = 5 ∨ i = 6 ∨ (7 ≤ i ∧
    (touched mode (keys i) ∨ (0 < due v ∧ keys i = addr.settlement)))

def Free (p : Ptr) (xs : List SerializedAccSpec) (keys : Nat → Key)
    (addr : RiskWire.Keys) (v : Portfolio.Row) (mode : Mode) (j : Ptr) :=
  ∀ i, i < xs.length → writes keys addr v mode i →
    ¬ inSpanNat (AccountView.dataPtr (accPtr p xs i)) (descriptor xs i).dataLen.toNat j

theorem inside (im : BytesAt s ptr raw.data) (sz : raw.data.length = 4393)
    (off : i < 64) (miss : ¬ inSpanNat ptr 4393 jptr) : TickPatch.outside ptr i jptr := by
  obtain ⟨a,b,c,d⟩ := TickCell.room im sz off
  have hi := im.fits
  rw [sz] at hi
  have pos : (ptr+33).toNat = ptr.toNat+33 := u64_add_ofNat_toNat_noWrap (k := 33) (by omega)
  unfold TickPatch.outside
  unfold inSpanNat at *
  omega

variable (h : Service s p xs len e keys addr)
    (eff : Receipt s post p xs len e keys addr v left right mode change out seq rev cashOut)
include h eff

theorem table : BankTable.Table s p xs len :=
  ⟨h.wire.wire,h.wire.low,(BankAlias.distinct h.canonical).mpr eff.admitted.1.2.2.1⟩

theorem selected (free : Free p xs keys addr v mode jptr)
    (hit : RiskWire.lookup (witnesses s p xs) name = some raw)
    (used : touched mode name ∨ (0 < due v ∧ name = addr.settlement)) :
    BytesAt s (BankReleaseLocator.ptr p xs keys name) raw.data ∧
    ¬ inSpanNat (BankReleaseLocator.ptr p xs keys name) raw.data.length jptr := by
  have dist := eff.admitted.1.2.2.1
  obtain ⟨i,lo,hi,eq,rfl⟩ := BankReleaseLookup.index h.canonical dist hit
  rw [← eq,BankReleaseLocator.identity dist lo hi,BankTable.size]
  exact ⟨(BankTable.slot (table h eff) hi).data,free i hi (by
    right;right;right;right;exact ⟨lo,eq.symm ▸ used⟩)⟩

theorem retained : BankRetain.Preserved (CollectTable.input s) post p xs len (writes keys addr v mode) := by
  have ready := eff.admitted.1
  have sh := ready.2.2.2.1
  have lo := ready.1.1
  have tab : BankTable.Table (CollectTable.input s) p xs len :=
    ⟨BankWithdrawalSlot.input h.wire,Nat.le_refl _,(table h eff).original⟩
  apply BankRetain.preserve tab
  intro j above free
  have m := free 2 (by omega) (by simp [writes])
  have ip := free 3 (by omega) (by simp [writes])
  have recSlot := free 5 (by omega) (by simp [writes])
  have cash := free 6 (by omega) (by simp [writes])
  rw [sh.margin.width] at m
  rw [sh.position.width] at ip
  rw [sh.record.width] at recSlot
  rw [sh.ledger.width] at cash
  apply eff.unchanged j above
  refine ⟨?_,recSlot,m,ip,cash,?_⟩
  · rcases eff.sites with ⟨_,rfl⟩|⟨_,oldRaw,raw,rfl,c⟩
    · trivial
    · obtain ⟨a,x⟩ := selected h eff free c.old.lookup (.inl (.inl rfl))
      obtain ⟨b,y⟩ := selected h eff free c.dest.lookup (.inl (.inr rfl))
      rw [c.old.size] at x
      rw [c.dest.size] at y
      exact ⟨inside a c.old.size c.old.off x,inside b c.dest.size c.dest.off y⟩
  · intro pos
    have pool := eff.pool
    rw [BankReleasePoolWrite.Pool,ite_eq_right (show Portfolio.due v ≠ 0 by omega)] at pool
    obtain ⟨r,_,sel,_⟩ := pool
    have miss := (selected h eff free sel (.inr ⟨pos,rfl⟩)).2
    rw [BankReleaseLookup.width h.canonical ready.2.2.1 (h.header ready).settlement sel] at miss
    unfold inSpanNat at miss
    dsimp only
    omega

end Program.BankReleasePreserved
