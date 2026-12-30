import FirmEnrollFront

namespace Program.FirmEnrollRequest
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmEnrollPay FirmEnrollOpen
variable {addr : List Bytes → Option Key}
open FirmEnrollBank
variable (h : Context s p xs len env addr keys) (many : 7 ≤ xs.length)
  (tag : Select s p len xs)
open FirmEnrollFront

abbrev Ready (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (env : Governance.Env)
    (k : UInt8) :=
  CreateFresh.Ready (row s p xs 1) (row s p xs 5) (row s p xs 6) 0 ∧
    env.derive (FirmWriteRule.firmSeeds (row s p xs 4)) = some ((row s p xs 5).account.key,k)

abbrev Budget (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  cost s 1750 ≤ funds s (payer p xs)

include h many

theorem prepare :
    request s p xs env addr = some bump ↔ Front s p xs (rt s env addr).env ∧
      (descriptor xs 5).lamports = 0 ∧ Ready s p xs env bump := by
  unfold request balances
  rw [balance h many]
  unfold FirmWriteRule.prepare
  by_cases zero : (descriptor xs 5).lamports = 0
  · simp only [zero]
    simp [guard,Option.bind_eq_some_iff,Front,Ready,MakerInitRule.fresh,
      CreateFresh.Ready,Creation.payer,rt,runtime,and_assoc]
    grind
  · have non : (descriptor xs 5).lamports.toNat ≠ 0 := by
      intro z; exact zero (UInt64.toNat_inj.mp z)
    cases eq : (descriptor xs 5).lamports.toNat with
    | zero => exact (non eq).elim
    | succ => simp [zero]

include tag

theorem mapping (zero : (descriptor xs 5).lamports = 0) :
    Mapping s (argsOf s (lane p xs)) (payer p xs) (dest p xs) (system p xs) (program p xs len)
      (base s) 2 1750 env (row s p xs 1) (row s p xs 5) (row s p xs 6)
      (FirmWriteRule.firmSeeds (row s p xs 4)) := by
  have x := linked h many
  rw [zero] at x
  exact BankSetupMap.mapping (scratch (Nat.le_trans (by decide) h.input.room) _) (by decide)
    x (h.lookup many tag)

theorem payment (front : Front s p xs (rt s env addr).env)
    (zero : (descriptor xs 5).lamports = 0) :
    openBook p len xs s = .ok bump t ↔ allocating s t p xs len bump := by
  have m := mapping h many tag zero
  exact opened m.input front.2.1 front.2.2.1 (h.credit many tag)

theorem execute :
    (gate p len xs s = .ok () s ∧ ∃ t, openBook p len xs s = .ok bump t) ↔
      request s p xs env addr = some bump ∧ Budget s p xs := by
  rw [check h many,prepare h many]
  constructor
  · rintro ⟨⟨front,_⟩,t,hit⟩
    have zero := free h many hit
    have perm := (CreateSingle.allocation (mapping h many tag zero)
      ((payment h many tag front zero).mp hit)).1
    exact ⟨⟨front,zero,perm.1,perm.2.1⟩,perm.2.2⟩
  · rintro ⟨⟨front,zero,ready,found⟩,cash⟩
    obtain ⟨t,hit⟩ := (CreateSingle.admissible (b := bump) (mapping h many tag zero)).mpr
      ⟨ready,found,cash⟩
    exact ⟨⟨front,rfl⟩,t,(payment h many tag front zero).mpr hit⟩

end Program.FirmEnrollRequest
