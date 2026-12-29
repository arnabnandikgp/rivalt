import BankEpochWire

namespace Program.BankEpochRoute
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTable BankAuthority Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {v w : SvmState} {code : Ptr}

open BankTrace

theorem rejected (a : SolanaM Unit) (silent : Silent a) (x : Ptr) (sample : Bool) (s : SvmState) :
    ∃ code v, (a >>= fun _ => FundWire.extra x sample) s = .err code v ∧ traceOf v = traceOf s := by
  have last : Silent (FundWire.extra x sample) := by
    unfold FundWire.extra
    apply BankTrace.bind (BankGovReject.next _)
    intro q
    apply BankTrace.bind (fun _ => rfl)
    intro i
    apply BankTrace.bind (BankTrace.require _ _)
    exact fun _ _ => rfl
  have keep := BankTrace.bind silent (fun _ => last) s
  cases eq : (a >>= fun _ => FundWire.extra x sample) s with
  | err c v => rw [eq] at keep;exact ⟨c,v,rfl,keep⟩
  | ok b v => simp [FundWire.extra,bind_ok_iff,SolanaM.fail] at eq

theorem report (wire : ValidSerializedInput s p xs len) (many : 8 ≤ xs.length) :
    let x := FundSampleRoute.slots p xs len
    FundWire.report p (UInt64.ofNat xs.length) (OwnerPair.message p xs) (OwnerPair.program p xs len) s =
      if xs.length = 8 then FundSampleRoute.execute x s
      else (FundSampleAdmission.admit x >>= fun _ => FundWire.extra x.x true) s := by
  have enough : UInt64.ofNat xs.length = 8 ↔ xs.length = 8 := by
    rw [← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64];rfl
  unfold FundWire.report
  rw [SetupDispatch.advance _ (wire.parse8_valid many)]
  simp only [beq_iff_eq,enough,FundSampleRoute.execute,FundSampleAdmission.admit,
    FundSampleRoute.step,FundSampleTransition.step,GovernRole.assoc]
  split <;> rfl

theorem finalize (wire : ValidSerializedInput s p xs len) (many : 5 ≤ xs.length) :
    let x := FundFinalRoute.slots p xs len
    FundWire.finalize p (UInt64.ofNat xs.length) (OwnerPair.message p xs) (OwnerPair.program p xs len) s =
      if xs.length = 5 then FundFinalRoute.execute x s
      else (FundFinalAdmission.admit x >>= fun _ => FundWire.extra x.x false) s := by
  have enough : UInt64.ofNat xs.length = 5 ↔ xs.length = 5 := by
    rw [← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64];rfl
  unfold FundWire.finalize
  rw [SetupDispatch.advance _ (wire.parse5_valid many)]
  simp only [beq_iff_eq,enough,FundFinalRoute.execute,FundFinalAdmission.admit,
    FundFinalAdmission.marketOp,FundFinalAdmission.writes,GovernRole.assoc]
  split <;> rfl

end Program.BankEpochRoute
