import CollectPath

namespace Program.CollectMarket
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath

/-! The first call derives the market key. Its result survives the
overwrite of the six-byte name used for the state lookup. -/
def buffer (s : SvmState) := s.stackSp-112

def args (s : SvmState) (slot : Ptr) :=
  let b := buffer s
  let u := {s with stackSp := b}
  let v := u.writeU64 (b+48) 0x74656b72616d
  OwnerScratch.pair (OwnerScratch.pair v b 0 (b+48) 6) b 16 slot 4

def search (s : SvmState) (slot pid : Ptr) :=
  let b := buffer s
  tryFindProgramAddress b 2 pid (b+64) (b+96) (args s slot)

def rename (s : SvmState) (b : Ptr) := s.writeU64 (b+48) 0x65746174736d

variable {s t : SvmState} {slot pid : Ptr} {k : Key}

theorem depth (room : 112 ≤ s.stackSp.toNat) :
    (buffer s).toNat+112 = s.stackSp.toNat := by
  rw [buffer,UInt64.toNat_sub_of_le s.stackSp 112 (UInt64.le_iff_toNat_le.mpr room),
    show (112:Ptr).toNat = 112 by rfl]
  omega

theorem stores (slot : Ptr) (room : 112 ≤ s.stackSp.toNat) :
    Frame s (args s slot) 112 := by
  have lo := depth room
  let b := buffer s
  have space : b.toNat+112 = s.stackSp.toNat := lo
  have first : OwnerScratch.Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have write := OwnerScratch.writeWord first 48 0x74656b72616d
    (by rw [show (48:Ptr).toNat = 48 by rfl];omega)
  have seed := OwnerScratch.writePair write 0 (b+48) 6 (by rw [UInt64.toNat_zero];omega)
  have last := OwnerScratch.writePair seed 16 slot 4 (by rw [show (16:Ptr).toNat = 16 by rfl];omega)
  exact ⟨lo,last.keep,rfl⟩

theorem ran (call : search s slot pid = .ok 0 t) :
    start slot pid s = .ok (buffer s) (rename t (buffer s)) := by
  have alloc : stackAlloc 112 s = .ok (buffer s) {s with stackSp := buffer s} := rfl
  unfold search args OwnerScratch.pair at call
  simp only [start,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU64,rawStoreU64,call]
  rfl

theorem returned (room : 112 ≤ s.stackSp.toNat)
    (addr : Address.result (search s slot pid) (buffer s+64) = some k) :
    ∃ u, start slot pid s = .ok (buffer s) u ∧ Frame s u 112 ∧
      Address.Stored u (buffer s+64) k := by
  obtain ⟨t,ok,key⟩ := (Address.returnedKey ..).mp addr
  have fr := stores slot room
  have d := depth room
  have top := s.stackSp.toNat_lt
  have p : (buffer s+48).toNat = (buffer s).toNat+48 :=
    u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have q : (buffer s+64).toNat = (buffer s).toNat+64 :=
    u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have b : (buffer s+96).toNat = (buffer s).toNat+96 :=
    u64_add_ofNat_toNat_noWrap (k := 96) (by omega)
  refine ⟨_,ran ok,?_⟩
  unfold search at ok
  have sp := tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok
  have level : t.stackSp.toNat+112 = s.stackSp.toNat := by rw [sp];exact fr.level
  have above (j : Ptr) (lo : (buffer s+64).toNat ≤ j.toNat) :
      (rename t (buffer s)).mem j = t.mem j :=
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have raw : BytesAt t (buffer s+64) (encode 32 k.toNat) :=
    ⟨by rw [width];omega,key⟩
  refine ⟨⟨level,?_,(CollectCall.quiet ok).trans fr.trace⟩,
    ⟨show t.stackSp.toNat ≤ (buffer s+64).toNat by omega,
      FundEvent.move raw (fun j lo _ => above j lo)⟩⟩
  intro j ge
  exact (above j (by omega)).trans
    ((CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (fr.keep _ ge))

end Program.CollectMarket
