import BankSchemaRole

namespace Program.BankSchemaRisk
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open Governance GovernInput
variable {e : Governance.Env} {g c d m u a : Raw} {ix : Bytes}
    {gov cfg dom pid mp sp rp code : Ptr}
open BankSchema

structure Known (e : Env) (d m a : Raw) : Prop where
  risk : Identified e a (GovernRisk.seeds d m) 0x0daa795200b17e82
  domain : CashWire.key a 11 = d.account.key
  parent : CashWire.key a 43 = m.account.key
  writable : a.account.writable = true
  boolean : byte a 242 ≤ 1

def Ready (m a : Raw) := byte a 8 = 7 ∧ field a 75 4 = field m 42 4

variable (h : GovernRisk.Linked s p xs len e g c d m u a ix)
    (known : Known e d m a)
include h known

theorem snapshot (yes : Ready m a) : GovernRisk.Snapshot e d m a :=
  ⟨BankSchema.record (width := 243) h.account h.size known.risk yes.1,
    known.domain,known.parent,yes.2,known.boolean,known.writable⟩

theorem inspect (ok : GovernGate.admitted s p xs len t) (no : ¬ Ready m a) :
    GovernRisk.inspect (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 5)
      (OwnerPair.program p xs len) t = .err 6004 t := by
  have f := (GovernGate.images h.shared ok).frame
  have im := after h.account f
  have mi := after h.shared.market f
  have id := keyAfter h.shared.authority.id f
  have domKey := keyAfter h.shared.authority.domainImage.info.address f
  have sz := h.size
  by_cases ver : byte a 8 = 7
  case neg =>
    have bad := BankSchema.bad (width := 243) im id sz (by omega) known.risk ver 6004
    simp only [GovernRisk.inspect,Bind.bind,SolanaM.bind,bad]
  have first := (GovernInput.record (e := e) (t := t) im id 243 0x0daa795200b17e82 sz (by omega)).mpr
    ⟨valid (width := 243) im sz known.risk ver,rfl⟩
  have w : requireWritable (accPtr p xs 5) Err.invalidAccountData t = .ok () t :=
    (requireWritable_ok_iff ..).mpr ⟨im.writable.mpr known.writable,rfl⟩
  have dom : requireKeyEq (data p xs 5+11) (AccountView.keyPtr (accPtr p xs 2))
      Err.invalidAccountData t = .ok () t :=
    (requireKeyEq_ok_iff ..).mpr
      ⟨(GovernInput.linked im domKey 11 (by omega)).mpr known.domain,rfl⟩
  have parent : requireKeyEq (data p xs 5+43) (AccountView.keyPtr (accPtr p xs 3))
      Err.invalidAccountData t = .ok () t :=
    (requireKeyEq_ok_iff ..).mpr
      ⟨(GovernInput.linked im mi.info.address 43 (by omega)).mpr known.parent,rfl⟩
  have wrong := mt (GovernRisk.fields im.bytes mi.bytes sz h.shared.ms).mp (fun eq => no ⟨ver,eq⟩)
  unfold data at dom parent
  simp only [GovernRisk.inspect,Bind.bind,SolanaM.bind,first,w,dom,parent,loadU32,rawLoadU32,
    beq_eq_false_iff_ne.mpr wrong]
  rfl

end Program.BankSchemaRisk
