import FirmEnrollBank

namespace Program.FirmEnrollFront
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

theorem cfgRecord (im : MakerHeader.Image s q cfg) (id : Address.Stored s pid e.clearing)
    (t : SvmState) :
    FirmPublish.header q pid 42 0x288348732b65272d s = .ok () t ↔
    FirmWriteRule.record e cfg 42 FirmWriteRule.cfgTag = true ∧ t = s := by
  rw [FirmPermitHeader.header im id (by decide)]
  simp only [FirmPermitHeader.Valid,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq,and_assoc]
  rfl

include h many

theorem check (t : SvmState) : gate p len xs s = .ok () t ↔
    Front s p xs (rt s env addr).env ∧ t = s := by
  have tab := table h
  have gov := BankTable.slot tab (i := 0) (by omega)
  have who := BankTable.slot tab (i := 1) (by omega)
  have id : Address.Stored s (program p xs len) (rt s env addr).env.clearing := by
    change Address.Stored s _ env.runtime.clearing
    rw [← h.pid]
    exact (BankLayout.instruction h.input.wire h.input.low).2.2
  have cfg := cfgRecord (e := (rt s env addr).env) (image h (i := 2) (by omega)) id
  have both := FirmPermitHeader.both (e := (rt s env addr).env) (image h (i := 3) (by omega))
    (image h (i := 4) (by omega)) id
  rw [gate,front]
  simp only [bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,⟨a,rfl⟩,_,⟨b,rfl⟩,_,⟨c,rfl⟩,_,d,f⟩
    obtain ⟨d,rfl⟩ := (cfg _).mp d
    obtain ⟨f,rfl⟩ := (both _).mp f
    exact ⟨⟨gov.signer.mp a,who.signer.mp b,who.writable.mp c,d,f⟩,rfl⟩
  · rintro ⟨⟨a,b,c,d,f⟩,rfl⟩
    exact ⟨_,⟨gov.signer.mpr a,rfl⟩,_,⟨who.signer.mpr b,rfl⟩,_,⟨who.writable.mpr c,rfl⟩,
      _,(cfg _).mpr ⟨d,rfl⟩,(both _).mpr ⟨f,rfl⟩⟩

theorem balance :
    funds s (dest p xs) = (descriptor xs 5).lamports.toNat :=
  congrArg UInt64.toNat (linked h many).funds

theorem free (openOk : openBook p len xs s = .ok bump t) :
    (descriptor xs 5).lamports = 0 := by
  have initial := (paid.mp openOk).1
  have link := linked h many
  have systemId := link.program.address.bytes.data
  simp [fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,Owner.check,require_ok_iff,
    CreateFresh.system systemId,AccountView.isExecutable,requireKeyEq_ok_iff,
    AccountView.lamports,AccountView.dataLen,link.funds,and_assoc] at initial
  grind

end Program.FirmEnrollFront
