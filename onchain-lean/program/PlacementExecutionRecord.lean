import PlacementMargin

namespace Program.PlacementExecutionRecord
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
variable {s t : SvmState} {d p m r pid : Ptr} {e : Env} {dom a terms : Raw}

def first (p pid : Ptr) : SolanaM Unit := do
  Govern.record p pid 124 0xa82d6fe0ceb6c985 6023
  requireWritable p

def last (d m p : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr p+42) (keyPtr d) 2001
  SolanaM.require ((← loadU8 (dataPtr p) 74) == (← loadU8 (dataPtr m) 78)) 6023

def check (d m p pid : Ptr) : SolanaM Unit := do
  first p pid
  PlacementSeed.check 0x63657865 (dataPtr p+10) p pid
  last d m p

def seeds (a : Raw) : List Bytes := [[101,120,101,99],field a 10 32]

def Rule (e : Env) (dom terms a : Raw) :=
  (Header e a 124 0xa82d6fe0ceb6c985 ∧ a.account.writable = true) ∧
  e.derive (seeds a) = some (a.account.key,byte a 9) ∧
  key a 42 = dom.account.key ∧ byte a 74 = byte terms 78

structure Input (s : SvmState) (d m p pid : Ptr) (e : Env) (dom terms a : Raw) : Prop where
  domainKey : Address.Stored s (keyPtr d) dom.account.key
  margin : Image s m terms
  image : Image s p a
  program : Address.Stored s pid e.runtime.clearing
  width : a.data.length = 124
  size : terms.data.length = 1698
  space : 88 ≤ s.stackSp.toNat
  address : Derives e a (seeds a) (PlacementSeed.result s 0x63657865 (dataPtr p+10) p pid)

theorem header (h : Input s d m p pid e dom terms a) (t : SvmState) :
    first p pid s = .ok () t ↔
      (Header e a 124 0xa82d6fe0ceb6c985 ∧ a.account.writable = true) ∧ t = s := by
  have head (u : SvmState) := GovernInput.record (e:=e) (t:=u) h.image h.program
    124 0xa82d6fe0ceb6c985 h.width (by rw [h.width];decide) 6023
  have w : (¬s.mem (p+ABI.accIsWritableOffset) = 0) ↔ a.account.writable = true := h.image.writable
  simp [first,bind_ok_iff,head,requireWritable_ok_iff,w,and_assoc]

theorem fields (addr : Address.Stored s (keyPtr d) dom.account.key)
    (im : Image s p a) (mi : Image s m terms)
    (width : a.data.length = 124) (size : terms.data.length = 1698) (t : SvmState) :
    last d m p s = .ok () t ↔ (key a 42 = dom.account.key ∧ byte a 74 = byte terms 78) ∧ t = s := by
  have eq : readPubkey s (dataPtr p+42) = readPubkey s (keyPtr d) ↔ key a 42 = dom.account.key :=
    GovernInput.linked im addr 42 (by omega)
  have left : s.mem (dataPtr p+74) = byte a 74 := AccountImage.asByte im.bytes 74 (by omega)
  have right : s.mem (dataPtr m+78) = byte terms 78 := AccountImage.asByte mi.bytes 78 (by omega)
  by_cases same : t = s
  · subst t
    simp [last,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,eq,loadU8,rawLoadU8,
      require_ok_iff,left,right,and_assoc]
  · simp [last,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,loadU8,rawLoadU8,
      require_ok_iff,same,and_assoc]

theorem checked (h : Input s d m p pid e dom terms a) :
    Spec s (check d m p pid s) 88 (Rule e dom terms a) := by
  have lookup := PlacementSeed.derive (e:=e) (src:=dataPtr p+10) (pid:=pid)
    0x63657865 (field a 10 32) h.image h.space h.address
  exact before (header h) (combine lookup (fun _ _ fr =>
    asSpec (fields (dom:=dom) (keyAfter h.domainKey fr) (after h.image fr) (after h.margin fr)
      h.width h.size)))

end Program.PlacementExecutionRecord
