import FirmEnrollProjection

namespace Program.FirmEnrollCalls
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
open FirmEnrollRequest
open BankSetupMap (Call Outside)
variable {i : Nat}
open FirmEnrollScope FirmEnrollStart
variable (opened : allocating s t p xs len bump)
    (initial : Blank s t u p xs len (rt s env addr).env bump)
    (pre : Front s p xs (rt s env addr).env)
open FirmEnrollAccess
open FirmEnrollInput
open FirmEnrollLedger FirmEnrollPlan

/-- An inner System instruction can be recorded only after the runtime
accepts the destination privilege. The balance check can still fail. -/
def Tried (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  let o := payer p xs
  let c := dest p xs
  let y := system p xs
  let pid := program p xs len
  gate p len xs s = .ok () s ∧ (row s p xs 5).account.writable = true ∧
  ∃ k t w ix fee, fresh o c y s = .ok () s ∧
    MakerInit.derive c pid (base s) 2 (argsOf s (lane p xs)) = .ok k t ∧
    CreateInvoke.Prepared t w o c y pid 1750 ix fee ∧ fee.toNat = cost s 1750 ∧
    ((∃ u, sysInvokeSignedC ix (ix+72) 2 (base s+96) 1 w = .ok 0 u) ↔ fee.toNat ≤ funds s o)

include h many tag

theorem attempts : Tried s p xs len ↔ (request s p xs env addr).isSome = true := by
  rw [Option.isSome_iff_exists]
  constructor
  · rintro ⟨front,writable,k,t,w,ix,fee,initial,found,prep,charge,result⟩
    have f := ((check h many _).mp front).1
    have both : Create.fresh (payer p xs) (dest p xs) (system p xs) s = .ok () s := by
      have link := linked h many
      have sign := link.signed.mpr f.2.1
      have priv := link.debit.mpr f.2.2.1
      have destOK := link.credit.mpr writable
      simp only [Create.fresh,fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
        requireSigner_ok_iff,requireWritable_ok_iff] at initial ⊢
      obtain ⟨_,⟨a,rfl⟩,_,⟨b,rfl⟩,rest⟩ := initial
      exact ⟨_,⟨a,rfl⟩,_,⟨sign,rfl⟩,_,⟨priv,rfl⟩,_,⟨b,rfl⟩,_,⟨destOK,rfl⟩,rest⟩
    have zero := ((CreateFresh.fresh (linked h many)).mp both).1.2.2.2.1
    obtain ⟨ready,b,derived⟩ := (MakerInitCalls.tried (mapping h many tag zero)).mp
      ⟨k,t,w,ix,fee,both,found,prep,charge,result⟩
    exact ⟨b,(prepare h many).mpr ⟨f,zero,ready,derived⟩⟩
  · rintro ⟨k,req⟩
    obtain ⟨f,zero,ready,found⟩ := (prepare h many).mp req
    have m := mapping h many tag zero
    obtain ⟨b,t,w,ix,fee,both,derived,prep,charge,result⟩ :=
      (MakerInitCalls.tried m).mpr ⟨ready,k,found⟩
    obtain ⟨initial,writable⟩ := (checked m.input f.2.1 f.2.2.1).mp both
    exact ⟨(check h many _).mpr ⟨f,rfl⟩,writable,b,t,w,ix,fee,initial,derived,prep,charge,result⟩

end Program.FirmEnrollCalls
