import GovernWrites

namespace Program.GovernReport
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput GovernRoute GovernCheck
open OwnerPair (message program)
open GovernRisk
open GovernWords
open GovernWrites

/-! The event reads two counters and the revised maintenance margin
after the stores. Only the previous margin comes from the old market. -/

structure Inputs (s : SvmState) (mp sp ap : Ptr) (m : Raw) (n q : UInt64) (prev v : UInt16) : Prop where
  room : 144 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  align : s.stackSp.toNat % 8 = 0
  ms : m.data.length = 83
  above : s.stackSp.toNat ≤ mp.toNat
  bound : mp.toNat + 83 ≤ 2^64
  identity : BytesAt s (mp+10) (field m 10 32 ++ field m 42 4)
  state : OwnerEmit.Field s (sp+42) n
  risk : OwnerEmit.Field s (ap+230) q
  before : encode 2 prev.toNat = field m 81 2
  after : s.readU16 (mp+81) = v

theorem identityBytes {s : SvmState} {mp : Ptr} {m : Raw} {v : Nat}
    (im : BytesAt s mp (marketBytes m v)) (ms : m.data.length = 83) :
    BytesAt s (mp+10) (field m 10 32 ++ field m 42 4) := by
  have h := overwrite m.data (encode 2 v) 81 (by rw [ms,width];decide)
  have size : (marketBytes m v).length = 83 := h.1.trans ms
  have fit := im.fits
  have off : (mp+10).toNat = mp.toNat+10 := u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have eq : ((marketBytes m v).drop 10).take 36 = field m 10 32 ++ field m 42 4 := by
    have first : (marketBytes m v).take 81 = m.data.take 81 := h.2.1
    have part (xs : Bytes) : (xs.drop 10).take 36 = ((xs.take 81).drop 10).take 36 := by
      simp [List.drop_take,List.take_take]
    rw [part,first,← part,show 36 = 32+4 from rfl,List.take_add,List.drop_drop]
    rfl
  refine ⟨by simp [field,ms];omega,?_⟩
  rw [← eq]
  apply Output.slice im 10 36
  intro j _
  rw [UInt64.ofNat_add,← UInt64.add_assoc]
  rfl

theorem wordField {s : SvmState} {p v : Ptr} {xs : Bytes} {k : Nat}
    (im : BytesAt s p (write64 xs k v)) (above : s.stackSp.toNat ≤ p.toNat)
    (room : k+8 ≤ xs.length) : OwnerEmit.Field s (p+UInt64.ofNat k) v := by
  have len := length64 xs k v room
  have bound := im.fits
  have off : (p+UInt64.ofNat k).toNat = p.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
  refine ⟨by omega,by omega,UInt64.toNat_inj.mp ?_⟩
  rw [read64 im k (by omega),read_write64 _ _ _ room]

theorem inputs {s : SvmState} {mp sp ap ip : Ptr} {m st a : Raw} {ix : Bytes}
    (im : Views s mp sp ap ip m st a ix) (v : UInt16) (n q : UInt64) :
    Inputs (posted s mp sp ap v n q) mp sp ap m n q (s.readU16 (mp+81)) v := by
  have w := writes im v n q
  have above := im.above
  have bound := im.market.fits
  have ms := im.ms
  have ss := im.ss
  have rs := im.rs
  have first := im.first
  have last := im.last
  have lev : (posted s mp sp ap v n q).stackSp = s.stackSp := rfl
  have len := length64 a.data 169 n (by omega)
  have mid := (overwrite (write64 a.data 169 n) (encode 2 v.toNat) 179 (by rw [width];omega)).1
  refine ⟨im.room,im.below,im.align,ms,above,by omega,identityBytes w.market ms,
    wordField (k := 42) w.state (by rw [lev];omega) (by omega),
    wordField (k := 230) w.risk (by rw [lev];omega) (by omega),?_,?_⟩
  · have x := (Output.recover (field m 81 2)).2
    rw [show (field m 81 2).length = 2 by simp [field,ms]] at x
    rw [(image im).previous]
    exact x
  · have h := overwrite m.data (encode 2 v.toNat) 81 (by rw [width];omega)
    have post := h.2.2.1
    rw [width] at post
    have size : (marketBytes m v.toNat).length = 83 := h.1.trans ms
    apply UInt16.toNat_inj.mp
    exact (OwnerRead.read16 w.market 81 (by omega)).trans (by
      rw [marketBytes,Wire.read,post,roundTrip _ _ v.toNat_lt])

end Program.GovernReport
