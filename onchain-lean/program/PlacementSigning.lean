import PlacementSeed

namespace Program.PlacementSigning
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
variable {s t : SvmState} {d p m r pid : Ptr} {e : Env} {dom a terms : Raw}

def final (d p : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr p+10) (keyPtr d) 2001
  SolanaM.require ((← loadU16 (dataPtr p) 74) == 7) 6002

theorem read (addr : Address.Stored s (keyPtr d) dom.account.key) (im : Image s p a)
    (size : a.data.length = 76) :
    final d p s = .ok () t ↔
      (key a 10 = dom.account.key ∧ Wire.read a.data 74 2 = 7) ∧ t = s := by
  have linked := GovernInput.linked im addr 10 (by omega)
  have sig : s.readU16 (dataPtr p+74) = 7 ↔ Wire.read a.data 74 2 = 7 := by
    have w : (s.readU16 (dataPtr p+74)).toNat = Wire.read a.data 74 2 :=
      OwnerRead.read16 im.bytes 74 (by omega)
    rw [← UInt16.toNat_inj,w];rfl
  have equal : readPubkey s (dataPtr p+10) = readPubkey s (keyPtr d) ↔ key a 10 = dom.account.key :=
    linked
  have get : loadU16 (dataPtr p) 74 s = .ok (s.readU16 (dataPtr p+74)) s := rfl
  rw [final,bind_ok_iff,OwnerContext.one]
  simp only [requireKeyEq_ok_iff,equal]
  constructor
  · rintro ⟨u,⟨yes,eq⟩,tail⟩
    subst u
    rw [CollectSequence.bind get,require_ok_iff,beq_iff_eq,sig] at tail
    exact ⟨⟨yes,tail.1⟩,tail.2⟩
  · rintro ⟨⟨yes,ok⟩,eq⟩
    refine ⟨s,⟨yes,rfl⟩,?_⟩
    rw [CollectSequence.bind get,require_ok_iff,beq_iff_eq,sig]
    exact ⟨ok,eq⟩

def seeds (dom : Raw) : List Bytes := [[115,105,103,110],asBytes dom.account.key]

def Rule (e : Env) (dom a : Raw) :=
  Header e a 76 0x639d0f8ee9227462 ∧ e.derive (seeds dom) = some (a.account.key,byte a 9) ∧
    key a 10 = dom.account.key ∧ Wire.read a.data 74 2 = 7

structure Input (s : SvmState) (d p pid : Ptr) (e : Env) (dom a : Raw) : Prop where
  domainKey : Address.Stored s (keyPtr d) dom.account.key
  image : Image s p a
  program : Address.Stored s pid e.runtime.clearing
  width : a.data.length = 76
  space : 88 ≤ s.stackSp.toNat
  address : Derives e a (seeds dom) (PlacementSeed.result s 0x6e676973 (keyPtr d) p pid)

theorem checked (h : Input s d p pid e dom a) :
    Spec s (PlacementHeaders.signing d p pid s) 88 (Rule e dom a) := by
  have header (u : SvmState) := GovernInput.record (e:=e) (t:=u) h.image h.program
    76 0x639d0f8ee9227462 h.width (by rw [h.width];decide) 6002
  have lookup := PlacementSeed.derive (e:=e) (src:=keyPtr d) (pid:=pid)
    0x6e676973 (asBytes dom.account.key) h.image h.space h.address
  have tail (u : SvmState) (_ : PlacementSeed.check 0x6e676973 (keyPtr d) p pid s = .ok () u)
      (fr : Frame s u 88) :
      Spec u (final d p u) 0 (key a 10 = dom.account.key ∧ Wire.read a.data 74 2 = 7) :=
    asSpec (fun _ => read (dom:=dom) (keyAfter h.domainKey fr) (after h.image fr) h.width)
  have parts : PlacementHeaders.signing d p pid =
      (Govern.record p pid 76 0x639d0f8ee9227462 6002 >>= fun _ =>
       PlacementSeed.check 0x6e676973 (keyPtr d) p pid >>= fun _ => final d p) := by
    simp only [PlacementSeed.check,GovernRole.assoc]
    rfl
  rw [parts]
  exact before header (combine lookup tail)

end Program.PlacementSigning
