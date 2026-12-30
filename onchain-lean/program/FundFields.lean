import FundDepth

namespace Program.FundFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth

def decodeDepth (a f : Raw) (ix : Bytes) : Depth :=
  ⟨Wire.read f.data 43 8,(FundingWire.int a 135 16).toNat,Wire.read f.data 53 2,
    Wire.read ix 96 8,Wire.read ix 104 8,Wire.read ix 112 8,Wire.read ix 128 8,Wire.read ix 120 8⟩

def guardWords (hi price target lots bids asks bps : Ptr) : Bool :=
  hi == 0 && 0 < price && price <= 1000000000000000 &&
    0 < target && target <= 1000000000000000 && 0 < lots && lots <= 100000000 &&
    lots <= bids && bids <= 200000000 && lots <= asks && asks <= 200000000 && bps <= 10000

structure Read (s : SvmState) (ap fp i : Ptr) (a f : Raw) (ix : Bytes) : Prop where
  risk : BytesAt s ap a.data
  fund : BytesAt s fp f.data
  instruction : BytesAt s i ix
  riskSize : a.data.length = 243
  fundSize : f.data.length = 283
  size : ix.length = 168

variable {s : SvmState} {ap fp i : Ptr} {a f : Raw} {ix : Bytes}

def Accepted (s : SvmState) (ap fp i : Ptr) :=
  guardWords (s.readU64 (ap+143)) (s.readU64 (ap+135)) (s.readU64 (fp+43)) (s.readU64 (i+96))
    (s.readU64 (i+104)) (s.readU64 (i+112)) (s.readU16 (fp+53)).toUInt64 = true

theorem price (h : Read s ap fp i a f ix) :
    (s.readU64 (ap+143) = 0 ∧ 0 < s.readU64 (ap+135) ∧ s.readU64 (ap+135) ≤ 1000000000000000) ↔
      0 < (decodeDepth a f ix).price ∧ (decodeDepth a f ix).price ≤ limit := by
  have raw : Wire.read a.data 135 16 =
      (s.readU64 (ap+135)).toNat + 2^64*(s.readU64 (ap+143)).toNat :=
    ObservePrice.wide h.risk 135 (by rw [h.riskSize];decide)
  have eq := ObservePrice.positive (s.readU64 (ap+135)) (s.readU64 (ap+143))
  dsimp only at eq
  rw [eq]
  simp only [decodeDepth,FundingWire.int,RiskWire.signed,raw,limit]
  omega

theorem low (h : Read s ap fp i a f ix) (g : Fields (decodeDepth a f ix)) :
    (s.readU64 (ap+135)).toNat = (decodeDepth a f ix).price := by
  have eq := ((price h).mpr ⟨g.1,g.2.1⟩).1
  have raw : Wire.read a.data 135 16 =
      (s.readU64 (ap+135)).toNat + 2^64*(s.readU64 (ap+143)).toNat :=
    ObservePrice.wide h.risk 135 (by rw [h.riskSize];decide)
  have lim := (s.readU64 (ap+135)).toNat_lt
  simp only [decodeDepth,FundingWire.int,RiskWire.signed,raw,eq,UInt64.toNat_zero]
  omega

theorem target (h : Read s ap fp i a f ix) :
    (s.readU64 (fp+43)).toNat = (decodeDepth a f ix).target :=
  read64 h.fund 43 (by rw [h.fundSize];decide)

theorem lots (h : Read s ap fp i a f ix) :
    (s.readU64 (i+96)).toNat = (decodeDepth a f ix).lots :=
  read64 h.instruction 96 (by rw [h.size];decide)

theorem deviation (h : Read s ap fp i a f ix) :
    (s.readU16 (fp+53)).toUInt64.toNat = (decodeDepth a f ix).deviation := by
  rw [UInt16.toNat_toUInt64]
  exact OwnerRead.read16 h.fund 53 (by rw [h.fundSize];decide)

theorem accepted (h : Read s ap fp i a f ix) :
    Accepted s ap fp i ↔ Fields (decodeDepth a f ix) := by
  have bids : (s.readU64 (i+104)).toNat = (decodeDepth a f ix).bids :=
    read64 h.instruction 104 (by rw [h.size];decide)
  have asks : (s.readU64 (i+112)).toNat = (decodeDepth a f ix).asks :=
    read64 h.instruction 112 (by rw [h.size];decide)
  simp only [Accepted,guardWords,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq]
  rw [and_assoc (a := s.readU64 (ap+143) = 0),price h]
  simp only [Fields,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,UInt64.toNat_zero,
    bids,asks,deviation h,lots h,target h,and_assoc]
  rfl

end Program.FundFields
