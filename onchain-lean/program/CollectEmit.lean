import CollectLog

namespace Program.CollectEmit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog

theorem logged {s : SvmState} {ctx slot pool row : Ptr} {xs ys zs : Bytes} {k : Key}
    (h : Inputs s ctx slot pool row xs ys zs k) (atoms : Ptr) :
    ∃ t, Collect.collectionEvent ctx slot pool row atoms s = .ok () t ∧
      GovernEmit.Emits s t (payload xs ys zs k atoms) := by
  let b := s.stackSp-264
  have slotSize := h.sizeSlot
  have poolSize := h.sizePool
  have rowSize := h.sizeRow
  obtain ⟨s0,first,b0⟩ := startHeader s 264 245 tag (by decide) (by decide) h.room
  obtain ⟨s1,op1,b1⟩ := b0.field h.shard 10 32 (by omega)
  obtain ⟨s2,op2,b2⟩ := b1.small h.position 0 (by omega)
  obtain ⟨s3,op3,b3⟩ := owner h.owner h.context h.fits b2
  obtain ⟨s4,op4,b4⟩ := b3.word h.shard 80 (by omega)
  obtain ⟨s5,op5,b5⟩ := amount b4 atoms
  obtain ⟨s6,op6,b6⟩ := b5.field h.position 4 24 (by omega)
  obtain ⟨s7,op7,b7⟩ := b6.field h.position 44 32 (by omega)
  obtain ⟨s8,op8,b8⟩ := b7.field h.position 28 16 (by omega)
  obtain ⟨s9,op9,b9⟩ := b8.field h.prepared 0 16 (by omega)
  obtain ⟨s10,op10,b10⟩ := b9.field h.prepared 48 32 (by omega)
  obtain ⟨s11,op11,b11⟩ := b10.field h.shard 48 32 (by omega)
  have final : Prefix 264 s s11 b (descriptor b 245 ++ payload xs ys zs k atoms) 245 := by
    simp only [payload,List.append_assoc]
    simp only [headerBytes,List.drop_zero,List.append_assoc] at b11
    exact b11
  have len := final.length
  rw [List.length_append,show (descriptor b 245).length = 16 by simp [descriptor,width]] at len
  have last := finishAt 245 (by decide) final.frame (by change _ = 245;omega)
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.frame.trace,final.frame.keeps⟩
  rw [parts]
  refine (bind_ok_iff ..).mpr ⟨_,_,first,?_⟩
  unfold emit
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at op9
  refine (bind_ok_iff ..).mpr ⟨(),_,op1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op7,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op8,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op9,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op10,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op11,?_⟩
  exact last

end Program.CollectEmit
