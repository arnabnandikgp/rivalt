import LaneCashCut

namespace Program.LaneCashAlias
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts terms current)
open LaneCashHost (clearing)
open CollectSequence (bind refused)
open GovernInput (Frame below)
open BankTable (record)
open BankWire (message)
open LaneCashSerial (fixedRows)
open LaneCashSerialInput (data)
open LaneCashCurrent (Front)
open LaneCashFixed (Fixed)
open LaneCashOpen (run check)
open LaneCashRoute (openCall limits)
open LaneCashEntry (Profile)
open BankCashAliases (First)
open LaneCashSurplus (Away)
open OwnerReceipt (visible)
open LaneCashCut (Attempt)
variable {s t u : SvmState} {a : Accounts} {rt : LaneCashHost.Runtime} {p len : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i : Nat} {code : Ptr} {cap slot : Raw}

def FailAfter (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (keys : Nat → Key) (code : Ptr) (post : SvmState) :=
  (¬ Away keys xs.length ∧ code = 2040 ∧ post = t) ∨
  (Away keys xs.length ∧
    ((73 < xs.length ∧ code = 6011 ∧ post = t) ∨
     (xs.length ≤ 73 ∧
      ((¬ BankWitnessKeys.Distinct keys xs.length ∧ code = 6008 ∧ post = t) ∨
       (BankWitnessKeys.Distinct keys xs.length ∧
        let fresh := current (fixedRows s p xs) (terms (message s p xs len))
        ((fresh = false ∧ code = 6023 ∧ post = t) ∨
         (fresh = true ∧ Attempt p len xs t code post)))))))

def Failure (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (keys : Nat → Key)
    (rt : LaneCashHost.Runtime) (code : Ptr) (post : SvmState) :=
  (xs.length < 9 ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (255 < xs.length ∧ code = 6011 ∧ post = s) ∨
  (9 ≤ xs.length ∧ xs.length ≤ 255 ∧
    ((openCall p len xs s = .err code post ∧ traceOf post = traceOf s) ∨
     (∃ t, openCall p len xs s = .ok () t ∧ Frame s t 824 ∧ Fixed xs ∧
       Front (clearing rt) (fixedRows s p xs) (message s p xs len) ∧
       FailAfter s t p len xs keys code post)))

variable (h : Profile s p len xs rt keys) (first : First xs keys)
    (dup : ¬BankAlias.Distinct keys xs.length)
include h

theorem revisions (fr : Frame s t 824) (fixed : Fixed xs) (lo : 9 ≤ xs.length)
    (ready : Front (clearing rt) (fixedRows s p xs) (message s p xs len)) :
    check p xs t = if current (fixedRows s p xs) (terms (message s p xs len)) then
      .ok () t else .err 6023 t := by
  have images (i : Nat) (lt : i < 9) : BytesAt t (data p xs i) (record s p xs i).data := by
    have slot := (BankSlot.setup h.input.wire h.input.low (BankTable.member (i:=i) (by omega))
      (fixed _ lt)).1
    exact OwnerScratch.keepInput slot.data (Nat.le_trans h.input.low slot.high) (below fr)
  obtain ⟨sz,ms,rs,_⟩ := LaneCashOpen.fields ready
  exact LaneCashCurrent.check (a:=fixedRows s p xs)
    (LaneCashSerialInput.signed h.input fr sz) (images 3 (by decide)) (images 8 (by decide)) ms rs

include first dup

theorem after (fr : Frame s t 824) (fixed : Fixed xs) (lo : 9 ≤ xs.length) (fit : xs.length ≤ 255)
    (ready : Front (clearing rt) (fixedRows s p xs) (message s p xs len)) :
    ∃ code post, run p len xs t = .err code post ∧ FailAfter s t p len xs keys code post := by
  classical
  have scan := LaneCashSurplus.decision h.input fr first h.canonical fixed lo fit dup
  rw [LaneCashOpen.parts]
  by_cases ok : Away keys xs.length
  · rw [ite_eq_left ok] at scan
    by_cases cap : xs.length ≤ 73
    · rw [ite_eq_left cap] at scan
      by_cases clear : BankWitnessKeys.Distinct keys xs.length
      · rw [ite_eq_left clear] at scan
        rw [bind scan]
        have op := revisions h fr fixed lo ready
        cases fresh : current (fixedRows s p xs) (terms (message s p xs len)) with
        | false =>
          rw [ite_eq_right (Bool.eq_false_iff.mp fresh)] at op
          exact ⟨_,_,refused op _,Or.inr ⟨ok,Or.inr ⟨cap,Or.inr ⟨clear,Or.inl ⟨fresh,rfl,rfl⟩⟩⟩⟩⟩
        | true =>
          rw [ite_eq_left fresh] at op
          rw [bind op]
          obtain ⟨c,u,err,cut⟩ := LaneCashCut.rollback p len xs t
          exact ⟨_,_,err,Or.inr ⟨ok,Or.inr ⟨cap,Or.inr ⟨clear,Or.inr ⟨fresh,cut⟩⟩⟩⟩⟩
      · rw [ite_eq_right clear] at scan
        exact ⟨_,_,refused scan _,Or.inr ⟨ok,Or.inr ⟨cap,Or.inl ⟨clear,rfl,rfl⟩⟩⟩⟩
    · rw [ite_eq_right cap] at scan
      exact ⟨_,_,refused scan _,Or.inr ⟨ok,Or.inl ⟨by omega,rfl,rfl⟩⟩⟩
  · rw [ite_eq_right ok] at scan
    exact ⟨_,_,refused scan _,Or.inl ⟨ok,rfl,rfl⟩⟩

theorem failed :
    ∃ code post, LaneCash.entry p s = .err code post ∧ Failure s p len xs keys rt code post ∧
      visible s (LaneCash.entry p s) = s := by
  rw [limits h.input]
  split
  · next lo =>
    split
    · next fit =>
      have room := h.space
      rcases LaneCashPrefix.opened h.input h.canonical lo (by omega) (h.addresses lo fit) with
        ⟨code,post,early,silent⟩|⟨t,op,fr,fixed,ready⟩
      · rw [refused early]
        exact ⟨_,_,rfl,Or.inr (Or.inr ⟨lo,fit,Or.inl ⟨early,silent⟩⟩),rfl⟩
      · obtain ⟨c,u,err,why⟩ := after h first dup fr fixed lo fit ready
        rw [bind op,err]
        exact ⟨_,_,rfl,Or.inr (Or.inr ⟨lo,fit,Or.inr ⟨t,op,fr,fixed,ready,why⟩⟩),rfl⟩
    · next hi => exact ⟨_,_,rfl,Or.inr (Or.inl ⟨by omega,rfl,rfl⟩),rfl⟩
  · next few => exact ⟨_,_,rfl,Or.inl ⟨by omega,rfl,rfl⟩,rfl⟩

omit h first dup in
theorem provisional {post : SvmState} (fail : Failure s p len xs keys rt code post) :
    traceOf post = traceOf s ∨ ∃ t, openCall p len xs s = .ok () t ∧
      traceOf t = traceOf s ∧ Attempt p len xs t code post := by
  rcases fail with ⟨_,_,rfl⟩|⟨_,_,rfl⟩|⟨_,_,⟨_,quiet⟩|⟨t,op,fr,_,_,why⟩⟩
  · exact Or.inl rfl
  · exact Or.inl rfl
  · exact Or.inl quiet
  · rcases why with ⟨_,_,rfl⟩|⟨_,⟨_,_,rfl⟩|⟨_,⟨_,_,rfl⟩|⟨_,⟨_,_,rfl⟩|⟨_,cut⟩⟩⟩⟩
    · exact Or.inl fr.trace
    · exact Or.inl fr.trace
    · exact Or.inl fr.trace
    · exact Or.inl fr.trace
    · exact Or.inr ⟨t,op,fr.trace,cut⟩

end Program.LaneCashAlias
