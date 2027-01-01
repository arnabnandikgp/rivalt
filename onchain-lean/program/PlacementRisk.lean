import PlacementListing

namespace Program.PlacementRisk
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
variable {s t : SvmState} {d p m r pid : Ptr} {e : Env} {dom a terms : Raw}

def inspect (d m p pid : Ptr) : SolanaM Unit := do
  FirmPublish.header p pid 243 0x0daa795200b17e82
  requireKeyEq (dataPtr p+11) (keyPtr d) 2001
  requireKeyEq (dataPtr p+43) (keyPtr m) 2001
  SolanaM.require ((← loadU32 (dataPtr p) 75) == (← loadU32 (dataPtr m) 42)) 6007

def Fields (e : Env) (dom terms a : Raw) :=
  FirmPermitHeader.Valid a e.runtime.clearing 243 0x0daa795200b17e82 ∧
    key a 11 = dom.account.key ∧ key a 43 = terms.account.key ∧ field a 75 4 = field terms 42 4

structure Input (s : SvmState) (d m p pid : Ptr) (e : Env) (dom terms a : Raw) : Prop where
  domainKey : Address.Stored s (keyPtr d) dom.account.key
  market : Image s m terms
  image : Image s p a
  program : Address.Stored s pid e.runtime.clearing
  width : a.data.length = 243
  size : terms.data.length = 83
  space : 112 ≤ s.stackSp.toNat
  address : Derives e a (GovernRisk.seeds dom terms) (GovernLookup.riskResult s d m p pid)

theorem fields (h : Input s d m p pid e dom terms a) (t : SvmState) :
    inspect d m p pid s = .ok () t ↔ Fields e dom terms a ∧ t = s := by
  have aLen := h.width
  have view : MakerHeader.Image s p a :=
    ⟨h.image.info,h.image.above,h.image.bytes,by omega⟩
  have head := FirmPermitHeader.header (size:=243) (disc:=0x0daa795200b17e82)
    view h.program (by decide)
  have x : readPubkey s (dataPtr p+11) = readPubkey s (keyPtr d) ↔ key a 11 = dom.account.key :=
    GovernInput.linked h.image h.domainKey 11 (by omega)
  have y : readPubkey s (dataPtr p+43) = readPubkey s (keyPtr m) ↔ key a 43 = terms.account.key :=
    GovernInput.linked h.image h.market.info.address 43 (by omega)
  have idx := GovernRisk.fields h.image.bytes h.market.bytes h.width h.size
  by_cases same : t = s
  · subst t
    simp [inspect,Fields,bind_ok_iff,OwnerContext.one,head,requireKeyEq_ok_iff,x,y,
      loadU32,rawLoadU32,require_ok_iff,idx,and_assoc]
  · simp [inspect,bind_ok_iff,OwnerContext.one,head,requireKeyEq_ok_iff,loadU32,rawLoadU32,
      require_ok_iff,same,and_assoc]

def Rule (e : Env) (dom terms a : Raw) :=
  Fields e dom terms a ∧ e.derive (GovernRisk.seeds dom terms) = some (a.account.key,byte a 9)

/-- Only the snapshot header and lookup. The financial validity and
revision of this snapshot are checked later, at order admission. -/
theorem checked (h : Input s d m p pid e dom terms a) :
    Spec s (PlacementHeaders.snapshot d m p pid s) 112 (Rule e dom terms a) := by
  have lookup := GovernLookup.risk (e:=e) (d:=d) (m:=m) (pid:=pid)
    (domainRaw:=dom) (marketRaw:=terms) h.image h.space h.address
  have parts : PlacementHeaders.snapshot d m p pid =
      (inspect d m p pid >>= fun _ => GovernLookup.riskKey d m p pid) := by
    simp only [inspect,GovernRole.assoc]
    rfl
  rw [parts]
  exact before (fields h) lookup

end Program.PlacementRisk
