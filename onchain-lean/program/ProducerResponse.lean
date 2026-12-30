import ProducerSlice

namespace Program.ProducerResponse
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerRule ProducerSlice OwnerScratch GovernInput
variable {s t : SvmState} {d expected : Ptr} {b : Raw} {k : Key}

def result (s : SvmState) (d : Ptr) (b : Raw) :=
  (args s d b).writeBytes (base s+16) (Sha256.hash b.data)

theorem response (h : Space s) (im : View s d b) :
    sha256 (base s) 1 (base s+16) (args s d b) = .ok 0 (result s d b) ∧
    BytesAt (result s d b) (base s+16) (Sha256.hash b.data) ∧
    Frame s (result s d b) 48 := by
  obtain ⟨nonnull,input⟩ := gathered h im
  have hi := top h
  have room := h.room
  have limit := s.stackSp.toNat_lt
  have off : (base s+16).toNat = (base s).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have nonzero : base s ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at hi;omega
  have out : base s+16 ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at off;omega
  have req : ((base s+16 == 0 || ((1:UInt64) != 0 &&
      (base s == 0 || (base s).toNat % 8 != 0)) || (1:UInt64) > 20000 ||
      (args s d b).hasNullSlice (base s) (1:UInt64).toNat) = false) := by
    change (_ || (args s d b).hasNullSlice (base s) 1) = false
    simp [nonnull,nonzero,out,h.aligned]
  have n := Sha256.hash_length b.data
  have fits : (base s+16).toNat + (Sha256.hash b.data).length ≤ 2^64 := by omega
  refine ⟨?_,RegisterShard.readBack (SvmState.readBytes_writeBytes_same _ _ _ fits) fits,?_,?_,?_⟩
  · unfold sha256 sysSha256
    rw [show (1:UInt64).toNat = 1 by rfl] at req ⊢
    simp only [req,Bool.false_eq_true,ite_false,input]
    rfl
  · unfold result
    rw [stackKept]
    exact hi
  · intro x above
    unfold result
    rw [SvmState.writeBytes_mem_outside _ _ _ _ fits (by omega)]
    exact (built h d b).keeps x above
  · exact (OwnerEvents.bytes ..).trans (built h d b).trace

theorem compare (h : Space s) (im : View s d b) (id : Address.Stored s expected k) :
    pubkeyEq (base s+16) expected (result s d b) =
      .ok (Sha256.hash b.data == Governance.asBytes k) (result s d b) := by
  obtain ⟨_,bytes,fr⟩ := response h im
  have eq := AccountImage.unique (by simp [AccountImage.pub,width,Sha256.hash_length])
    (AccountImage.pubAt (result s d b) (base s+16)) bytes.data
  have ex := AccountImage.unique (by simp [AccountImage.pub,width])
    (AccountImage.pubAt (result s d b) expected) (keyAfter id fr).bytes.data
  refine (pubkeyEq_ok_iff ..).mpr ⟨?_,rfl⟩
  rw [Bool.eq_iff_iff,beq_iff_eq,decide_eq_true_eq,← AccountImage.samePub,eq,ex]
  rfl

theorem approved (h : Space s) (im : View s d b) (id : Address.Stored s expected k) :
    ProducerCode.approved (AccountView.dataPtr d) (ProducerFormat.size b) expected s =
    if Sha256.hash b.data == Governance.asBytes k then .ok () (result s d b)
    else .err 6015 (result s d b) := by
  have run := (response h im).1
  have init : stackAlloc 48 s = .ok (base s) {s with stackSp := base s} := rfl
  have seed : Owner.seed (base s) 0 (AccountView.dataPtr d) (ProducerFormat.size b)
      {s with stackSp := base s} = .ok () (args s d b) := rfl
  have pass : Owner.check ((0:Ptr) == 0) (result s d b) = .ok () (result s d b) := rfl
  rw [ProducerCode.approved,MakerClock.bind init,MakerClock.bind seed,MakerClock.bind run,
    MakerClock.bind pass,requireKeyEq,MakerClock.bind (compare h im id)]
  cases (Sha256.hash b.data == Governance.asBytes k) <;> rfl

end Program.ProducerResponse
