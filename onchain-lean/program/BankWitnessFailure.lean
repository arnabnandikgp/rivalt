import BankWitnessOriginal

namespace Program.BankWitnessFailure
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
variable {seen : Ptr} {q : UInt8}

open BankCashAliases BankCashRemaining BankWithdrawalPrefix
variable (h : Profile s p xs len r keys true) (first : First xs keys)
    (busy : ¬ Clear (dataRows s p xs).m)

open BankCashUniquePass

def Attempt (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr)
    (post : SvmState) :=
  let run := portfolio (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) t
  run = .err code post ∨ (run = .ok () post ∧ code = 6028)

def Failure (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (keys : Nat → Key) (code : Ptr) (post : SvmState) :=
  Early s p xs len code post ∨ ∃ t, Reached s p xs len t ∧
    ((¬ BankWithdrawalStart.idle (dataRows s p xs).m ∧ code = 6042 ∧ post = t) ∨
    (BankWithdrawalStart.idle (dataRows s p xs).m ∧
      ((¬ NoWriter keys xs.length ∧ code = 2040 ∧ post = t) ∨
       (NoWriter keys xs.length ∧
        ((73 < xs.length ∧ code = 6011 ∧ post = CollectAllocate.prepare t (layout p xs len)) ∨
         (xs.length ≤ 73 ∧
          ((¬ BankWitnessKeys.Distinct keys xs.length ∧ code = 6008 ∧ post = t) ∨
           (BankWitnessKeys.Distinct keys xs.length ∧ Attempt s t p xs len code post))))))))

include h first busy

theorem failed (dup : ¬ BankAlias.Distinct keys xs.length)
    (err : CashSigned.entry p s = .err code post) : Failure s p xs len keys code post := by
  rcases prefixResult h with ⟨_,_,e,early⟩|⟨t,pre⟩
  · rw [err] at e
    cases e
    exact .inl early
  refine .inr ⟨t,pre,?_⟩
  by_cases idle : BankWithdrawalStart.idle (dataRows s p xs).m
  case neg =>
    rw [(active h pre idle).1] at err
    cases err
    exact .inl ⟨idle,rfl,rfl⟩
  refine .inr ⟨idle,?_⟩
  obtain ⟨fit,wide,step⟩ := pre
  have sh := checked h.wire (by have := h.room;omega) fit.1 step
  have frame := (admission h fit.1 sh).frame _ step
  have view := BankWithdrawalRoute.margin h fit.1 step
  have scan := BankCashRemaining.outcome h.wire frame fit.1 view rfl (w := true) (fun _ => idle)
  rw [BankWithdrawalRoute.route h fit wide step,BankWithdrawalStart.run] at err
  have writer := BankCashAliases.clean first h.canonical fit sh
  by_cases clean : NoWriter keys xs.length
  case neg =>
    rw [dite_eq_right (fun x => clean (writer.mp x))] at scan
    simp only [Bind.bind,SolanaM.bind,scan] at err
    cases err
    exact .inl ⟨clean,rfl,rfl⟩
  rw [dite_eq_left (writer.mpr clean)] at scan
  refine .inr ⟨clean,?_⟩
  by_cases cap : xs.length ≤ 73
  case neg =>
    have high : 64 < (UInt64.ofNat xs.length-9).toNat := by
      have id : (UInt64.ofNat xs.length).toNat = xs.length := by
        rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.wire.lenLt64]
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by change 9 ≤ _;omega)),
        show (9:Ptr).toNat = 9 by rfl]
      omega
    rw [dite_eq_left (fun _ => .inr (.inl (Nat.lt_of_not_ge cap)))] at scan
    simp only [Bind.bind,SolanaM.bind,scan,BankWithdrawalLimit.tooMany _ view idle busy high] at err
    cases err
    exact .inl ⟨by omega,rfl,rfl⟩
  refine .inr ⟨cap,?_⟩
  have keysOK := BankWitnessKeys.keysMatch first h.canonical fit.2
  by_cases fresh : BankWitnessKeys.Distinct keys xs.length
  case neg =>
    have bad : ¬ ValidTail (dataRows s p xs).m xs := fun valid =>
      fresh (keysOK.mp ((valid.resolve_left busy).resolve_left (Nat.not_lt.mpr cap)))
    rw [dite_eq_right (fun x => bad (x rfl))] at scan
    simp only [Bind.bind,SolanaM.bind,scan] at err
    cases err
    exact .inl ⟨fresh,rfl,rfl⟩
  refine .inr ⟨fresh,?_⟩
  have ne : flag (dataRows s p xs).m xs ≠ 0 :=
    fun eq => dup ((BankWitnessOriginal.distinct h first fit sh).mp ((required busy cap).mp eq))
  rw [dite_eq_left (fun _ => .inr (.inr (keysOK.mpr fresh))),ite_eq_left rfl] at scan
  rw [SetupDispatch.advance _ scan,ite_eq_right (by simp [ne])] at err
  unfold Attempt
  cases eq : portfolio (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) t with
  | err c u =>
    simp only [Bind.bind,SolanaM.bind,eq] at err
    cases err
    exact .inl rfl
  | ok v u =>
    cases v
    simp only [Bind.bind,SolanaM.bind,eq] at err
    cases err
    exact .inr ⟨rfl,rfl⟩

end Program.BankWitnessFailure
