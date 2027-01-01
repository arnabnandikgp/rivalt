import MakerManageLookup

namespace Program.MakerManageController
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule

open MakerManageLookup
open AccountImage (keyEq)

theorem run :
    MakerManage.controller a b s =
      match search s b with
      | .ok rc u => (do
          Owner.check (rc == 0)
          requireKeyEq (buf s+80) (name a) Err.invalidSeeds : SolanaM Unit) u
      | .err code u => .err code u := by
  have alloc : stackAlloc 128 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [MakerManage.controller,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU16,rawStoreU16,
    storeU64,rawStoreU64,search,args,OwnerScratch.pair]
  cases ret : search s b <;> unfold search args OwnerScratch.pair at ret <;> rw [ret] <;> rfl

theorem found {k : Key} (room : 128 ≤ s.stackSp.toNat) (im : Address.Stored s (name a) k) :
    MakerManage.controller a b s = .ok () t ↔
      result s b = some k ∧ search s b = .ok 0 t := by
  rw [run,result]
  cases call : search s b with
  | err => simp
  | ok rc u =>
    by_cases zero : rc = 0
    · subst rc
      have eq := keyEq (Address.resultKey u (buf s+80)) (keyAfter im (returned room call)).bytes.data
      simp [bind_ok_iff,Owner.check,require_ok_iff,requireKeyEq_ok_iff,eq]
      <;> grind
    · simp [bind_ok_iff,Owner.check,require_ok_iff,zero]

theorem spec {k : Key} (room : 128 ≤ s.stackSp.toNat) (im : Address.Stored s (name a) k)
    (b : Ptr) : Spec s (MakerManage.controller a b s) 128 (result s b = some k) := by
  constructor
  · simp only [GovernProof.Success,found room im]
    constructor
    · rintro ⟨_,ok,_⟩;exact ok
    · intro ok
      have yes := ok
      unfold result at yes
      cases eq : search s b with
      | err => rw [eq] at yes;contradiction
      | ok rc u =>
        rw [eq] at yes
        by_cases zero : rc = 0
        · subst rc;exact ⟨u,ok,rfl⟩
        · simp [zero] at yes
  · intro t ok
    exact returned room ((found room im).mp ok).2

theorem quiet (a b : Ptr) : BankTrace.Silent (MakerManage.controller a b) := by
  intro s
  have tr := BankActiveQuiet.search (buf s) 2 (buf s+48) (buf s+80) (buf s+112) (args s b)
  change observed (search s b) = traceOf s at tr
  rw [run]
  cases eq : search s b with
  | err => rw [eq] at tr;exact tr
  | ok rc u =>
    rw [eq] at tr
    exact (BankTrace.bind (BankTrace.require _ _) (fun _ => BankTrace.key _ _ _) u).trans tr

end Program.MakerManageController
