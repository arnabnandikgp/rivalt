import PlacementRisk

namespace Program.PlacementLayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
variable {s t : SvmState} {d p m r pid : Ptr} {e : Env} {dom a terms : Raw}

def links (d m p : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr p+10) (keyPtr d) 2001
  SolanaM.require ((← loadU32 (dataPtr p) 42) == (← loadU32 (dataPtr m) 42)) 6021

def Fields (dom terms a : Raw) :=
  key a 10 = dom.account.key ∧ Wire.read a.data 42 4 = Wire.read terms.data 42 4

theorem fields (addr : Address.Stored s (keyPtr d) dom.account.key)
    (layout : Image s p a) (market : Image s m terms)
    (width : a.data.length = 64) (size : terms.data.length = 83) (t : SvmState) :
    links d m p s = .ok () t ↔ Fields dom terms a ∧ t = s := by
  have x : readPubkey s (dataPtr p+10) = readPubkey s (keyPtr d) ↔ key a 10 = dom.account.key :=
    GovernInput.linked layout addr 10 (by omega)
  have idx : s.readU32 (dataPtr p+42) = s.readU32 (dataPtr m+42) ↔
      Wire.read a.data 42 4 = Wire.read terms.data 42 4 := by
    have lhs : (s.readU32 (dataPtr p+42)).toNat = Wire.read a.data 42 4 := read32 layout.bytes 42 (by omega)
    have rhs : (s.readU32 (dataPtr m+42)).toNat = Wire.read terms.data 42 4 := read32 market.bytes 42 (by omega)
    rw [← UInt32.toNat_inj,lhs,rhs]
  by_cases same : t = s
  · subst t
    simp [links,Fields,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,x,
      loadU32,rawLoadU32,require_ok_iff,idx,and_assoc]
  · simp [links,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,loadU32,rawLoadU32,
      require_ok_iff,same,and_assoc]

theorem checked (h : RegisterGuard.Layout s p pid e a)
    (addr : Address.Stored s (keyPtr d) dom.account.key)
    (mi : Image s m terms) (size : terms.data.length = 83) :
    Spec s (PlacementHeaders.layout d m p pid s) 96
      (Registry.layoutOK e a ∧ Fields dom terms a) := by
  have parts : PlacementHeaders.layout d m p pid =
      (Register.layout p pid >>= fun _ => links d m p) := rfl
  rw [parts]
  exact combine (RegisterGuard.layout h) (fun _ _ f =>
    asSpec (fields (dom:=dom) (keyAfter addr f) (after h.info f) (after mi f) h.size size))

end Program.PlacementLayout
