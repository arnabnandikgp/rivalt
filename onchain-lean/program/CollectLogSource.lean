import CollectPayload
import WideMemory

namespace Program.CollectLogSource
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog Portfolio WideMemory

/-! Reconstruct the actual pool and row images after the writes.
The two key images and the original position are the event's inputs. -/
def image (s : SvmState) (p : Ptr) (n : Nat) :=
  (List.range n).map (fun i => s.mem (p+UInt64.ofNat i))

theorem read (s : SvmState) (p : Ptr) (n : Nat) (fit : p.toNat+n ≤ 2^64)
    (lo : s.stackSp.toNat ≤ p.toNat) : Source s p (image s p n) := by
  exact ⟨⟨by simpa [image] using fit,by intro j hj;simp [image]⟩,lo⟩

structure Record (s : SvmState) (ctx slot p r : Ptr) (m : Raw) (i : Nat)
    (domain account : Key) : Prop where
  key : BytesAt s (p+10) (asBytes domain)
  owner : Source s (s.readU64 (ctx+16)) (asBytes account)
  slotData : Source s slot (m.data.drop (154+96*i))
  room : 154+96*i+76 ≤ m.data.length
  below : s.stackSp.toNat ≤ ctx.toNat
  gap : ctx.toNat+160 ≤ r.toNat
  above : r.toNat+80 ≤ p.toNat
  fits : p.toNat+88 ≤ 2^64
  space : 264 ≤ s.stackSp.toNat

variable {s : SvmState} {ctx slot p r : Ptr} {m : Raw} {i : Nat} {domain account : Key}

theorem input (h : Record s ctx slot p r m i domain account) :
    Inputs s ctx slot p r (m.data.drop (154+96*i)) (image s p 88) (image s r 80) account := by
  obtain ⟨_,owner,source,len,lo,mid,hi,fit,space⟩ := h
  have pos : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  exact ⟨source,read _ _ _ fit (by omega),read _ _ _ (by omega) (by omega),owner,by omega,
    by omega,by rw [List.length_drop];omega,by simp [image],by simp [image],space⟩

theorem key (h : Record s ctx slot p r m i domain account) :
    Wire.read (image s p 88) 10 32 = domain.toNat := by
  have inside := ((input h).shard.part 10 32 (by simp [image])).image
  have eq : ((image s p 88).drop 10).take 32 = asBytes domain := by
    apply List.ext_getElem (by simp [image,asBytes,width])
    intro j hj hk
    exact (inside.data _ hj).symm.trans (h.key.data _ hk)
  rw [Wire.read,eq,asBytes]
  exact Wire.roundTrip _ _ domain.isLt

theorem receipt (h : Record s ctx slot p r m i domain account) (x : Row) (y : Collection)
    (atoms seq : Ptr) (market : x.market = RiskWire.marketAt m i)
    (leg : x.leg = RiskWire.readLeg m i) (counter : s.readU64 (p+80) = seq)
    (charge : (atoms.toNat : Int) = y.atoms)
    (checkpoint : value s r = (y.position.checkpoint % 2^128).toNat)
    (due : (value s (r+48) : Int) = y.pool) (dust : (value s (r+64) : Int) = y.dust) :
    ∃ t, Collect.collectionEvent ctx slot p r atoms s = .ok () t ∧
      GovernEmit.Emits s t (Cross.collectionLog domain account x y seq
        (value s (p+48)) (value s (p+64))) ∧ t.stackSp = s.stackSp-264 := by
  have src := input h
  have pool := src.shard.image
  have row := src.prepared.image
  have seqEq : Wire.read (image s p 88) 80 8 = seq.toNat := by
    rw [← OwnerImage.read64 pool 80 (by simp [image])]
    exact congrArg UInt64.toNat counter
  have cp : Wire.read (image s r 80) 0 16 = (y.position.checkpoint % 2^128).toNat := by
    rw [← WideMemory.read row 0 (by simp [image]),show UInt64.ofNat 0 = 0 by rfl,
      UInt64.add_zero,checkpoint]
  have price : (Wire.read (image s r 80) 48 16 : Int) = y.pool := by
    rw [← WideMemory.read row 48 (by simp [image])];exact due
  have left : (Wire.read (image s r 80) 64 16 : Int) = y.dust := by
    rw [← WideMemory.read row 64 (by simp [image])];exact dust
  obtain ⟨t,ok,log⟩ := CollectEmit.logged src atoms
  rw [CollectPayload.agrees m i x y domain account _ _ _ _ h.room src.sizePool src.sizeRow
    market leg (key h) seqEq charge cp price left,← WideMemory.read pool 48 (by simp [image]),
    ← WideMemory.read pool 64 (by simp [image])] at log
  exact ⟨t,ok,log,CollectLogLevel.depth ok⟩

end Program.CollectLogSource
