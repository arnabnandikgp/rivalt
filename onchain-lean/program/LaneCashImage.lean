import LaneCashDebit

namespace Program.LaneCashImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashBacking (Allocation)
open LaneCashPosted (Output)
open LaneEndField (len)
variable {s t : SvmState} {l p ctx : Ptr} {a : Allocation} {cash pool : Raw} {xs : Bytes}
    {i n : Nat}

theorem initial (b : BytesAt s p xs) (fit : n ≤ xs.length)
    (unchanged : ∀ j : Ptr, p.toNat ≤ j.toNat → j.toNat < p.toNat+n → t.mem j = s.mem j) :
    Program.Output.Span t p (xs.take n) := by
  have top := b.fits
  intro k hk
  have len : k < n := by rw [List.length_take] at hk;omega
  have off : (p+UInt64.ofNat k).toNat = p.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
  rw [unchanged _ (by omega) (by omega),b.data _ (by omega),List.getElem_take]

theorem append (pre : Program.Output.Span t p (xs.take i)) (fit : i+8 ≤ xs.length)
    {v : Nat} (read : (t.readU64 (p+UInt64.ofNat i)).toNat = v) :
    Program.Output.Span t p ((put xs i (encode 8 v)).take (i+8)) := by
  have head : (xs.take i).length = i := by rw [List.length_take];omega
  have len : (xs.take i ++ encode 8 v).length = i+8 := by rw [List.length_append,head,width]
  rw [put,← len,List.take_left]
  exact Program.Output.join head pre (Program.Output.word64 read)

theorem fees (b : BytesAt s p xs) (fit : 60 ≤ xs.length)
    (pre : Program.Output.Span t p (xs.take 52))
    (stable : ∀ j : Ptr, p.toNat+52 ≤ j.toNat → j.toNat < p.toNat+60 → t.mem j = s.mem j) :
    Program.Output.Span t p (xs.take 60) := by
  have top := b.fits
  rw [show 60 = 52+8 by rfl,List.take_add]
  apply Program.Output.join (n:=52) (by rw [List.length_take];omega) pre
  apply Program.Output.slice b 52 8
  intro k hk
  have off : (p+UInt64.ofNat (52+k)).toNat = p.toNat+(52+k) := u64_add_ofNat_toNat_noWrap (by omega)
  rw [UInt64.add_assoc,← UInt64.ofNat_add,stable _ (by omega) (by omega)]

def poolBytes (pool : Raw) (a : Allocation) :=
  put pool.data 48 (encode 16 a.pool ++ encode 16 a.surplus ++ encode 8 a.sequence)

theorem shard (h : Output s t l p a) (layout : LaneCashJournal.Layout ctx l p)
    (raw : BytesAt s p pool.data) (size : pool.data.length = 88) :
    BytesAt t p (poolBytes pool a) := by
  have sep := layout.separate
  have pre : Program.Output.Span t p (pool.data.take 48) :=
    initial raw (by omega) (fun j _ _ => h.keep j (by omega) (by omega) (by omega))
  have hi := layout.endPool
  have off : (p+48).toNat = p.toNat+48 := u64_add_ofNat_toNat_noWrap (k:=48) (by omega)
  have q := LaneCashPacked.words t (p+48) (by omega)
  rw [UInt64.add_assoc,show (48:Ptr)+16 = 64 by decide,h.fields.principal,h.fields.extra] at q
  have size48 : (pool.data.take 48).length = 48 := by simp [size]
  refine ⟨by simp [poolBytes,put,width,size];omega,?_⟩
  change Program.Output.Span t p (poolBytes pool a)
  rw [poolBytes,put,List.drop_of_length_le (by simp [size,width]),List.append_nil]
  apply Program.Output.join (n:=48) size48 pre
  refine Program.Output.join (n:=32) (by simp [width]) q.data ?_
  rw [UInt64.add_assoc,show UInt64.ofNat 48+UInt64.ofNat 32 = 80 by decide]
  exact Program.Output.word64 h.fields.revision

theorem ledger (h : Output s t l p a) (layout : LaneCashJournal.Layout ctx l p)
    (raw : BytesAt s l cash.data) (size : cash.data.length = 76) :
    BytesAt t l (LaneEndLedger.record cash a.ledger).data := by
  have sep := layout.separate
  have pre : Program.Output.Span t l (cash.data.take 44) :=
    initial raw (by omega) (fun j _ _ => h.keep j (by omega) (by omega) (by omega))
  let v := t.readU64 (l+44)
  let next := s.writeU64 (l+44) v
  have active := append pre (by omega) h.fields.active
  have im : BytesAt next l (put cash.data 44 (encode 8 a.ledger.active)) := by
    rw [← h.fields.active]
    exact (StoreImage.word raw 44 v (by omega)).data
  have len := (overwrite cash.data (encode 8 a.ledger.active) 44 (by rw [width];omega)).1
  have off : (l+44).toNat = l.toNat+44 := u64_add_ofNat_toNat_noWrap (k:=44)
    (by have := layout.last;omega)
  have sameFees : ∀ j : Ptr, l.toNat+52 ≤ j.toNat → j.toNat < l.toNat+60 →
      t.mem j = next.mem j := by
    intro j lo hi
    have := layout.last
    exact (h.keep j (by omega) (by omega) (by omega)).trans
      (MemBytes.writeU64_mem_outside s (l+44) j v (by omega) (by omega)).symm
  have stable := fees im (by omega) active sameFees
  have alloc := append stable (by omega) h.fields.allocated
  have plus := (overwrite (put cash.data 44 (encode 8 a.ledger.active))
    (encode 8 a.ledger.settlement) 60 (by rw [width];omega)).1
  have last := append alloc (by omega) h.fields.counter
  have total : (LaneEndLedger.record cash a.ledger).data.length = 76 := by
    rw [LaneEndLedger.record,LaneEndField.len (by rw [LaneEndField.len
      (by rw [LaneEndField.len (by omega)];omega),LaneEndField.len (by omega)];omega),
      LaneEndField.len (by rw [LaneEndField.len (by omega)];omega),LaneEndField.len (by omega),size]
  refine ⟨by rw [total];exact layout.last,?_⟩
  change Program.Output.Span t l ((LaneEndLedger.record cash a.ledger).data.take 76) at last
  rw [List.take_of_length_le (Nat.le_of_eq total)] at last
  exact last

end Program.LaneCashImage
