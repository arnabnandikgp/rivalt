import ObserveBoundary

namespace Program.ObserveSaveMark
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveWrite ObserveBoundary

open ObserveTime (Values)

def index (f : Raw) := 67 + 4*Wire.read f.data 63 4

def store (ap dest now deadline clock : Ptr) : SolanaM Unit := do
  if deadline < 0x8000000000000000 && now <= deadline then
    ObserveBoundary.save ap dest now
  latest dest now clock

theorem route {s : SvmState} {fp : Ptr} {f : Raw}
    (fund : BytesAt s fp f.data) (size : f.data.length = 283)
    (count : Wire.read f.data 63 4 ≤ 32) (ap clock : Ptr) :
    Observe.retain ap fp clock s = store ap (fp+UInt64.ofNat (index f)) (s.readU64 (clock+32))
      (s.readU64 (ap+205)) clock s := by
  have n : (s.readU32 (fp+63)).toUInt64.toNat = Wire.read f.data 63 4 := by
    rw [UInt32.toNat_toUInt64]
    exact read32 fund 63 (by omega)
  have cap : (s.readU32 (fp+63)).toUInt64 ≤ 32 := UInt64.le_iff_toNat_le.mpr
    (by rw [n];exact count)
  have addr : fp+67+4*(s.readU32 (fp+63)).toUInt64 = fp+UInt64.ofNat (index f) := by
    rw [index,← n,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.ofNat_toNat,UInt64.add_assoc];rfl
  simp only [Observe.retain,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU32,rawLoadU32,
    Owner.check,SolanaM.require,cap,decide_true,ite_true,SolanaM.pure,addr]
  split <;> rename_i h <;> simp only [store,h,ite_true,ObserveBoundary.save,latest,
    GovernRole.assoc] <;> rfl

theorem save {s : SvmState} {ap fp clock : Ptr} {a f : Raw} {e : Env}
    (snap : BytesAt s ap a.data) (sz : a.data.length = 243)
    (fund : BytesAt s fp f.data) (size : f.data.length = 283)
    (count : Wire.read f.data 63 4 ≤ 32) (time : Values s clock e.clock)
    (pos : 0 ≤ e.clock.time) (above : clock.toNat+8 ≤ fp.toNat) (sep : ap.toNat+243 ≤ fp.toNat) :
    ∃ post, Observe.retain ap fp clock s = .ok () post ∧
      Block 283 s post fp (Observation.retain e a f).data := by
  let now := s.readU64 (clock+32)
  let limit := s.readU64 (ap+205)
  have deadline : limit.toBitVec.toInt = RiskWire.signed a.data 205 8 :=
    OwnerDelegate.signedRead (read64 snap 205 (by omega))
  have positive : 0 ≤ now.toBitVec.toInt := by rw [show now.toBitVec.toInt = e.clock.time from time.now];exact pos
  have eq := ObserveBoundary.compare now limit positive
  have val := value now positive
  rw [deadline,show now.toBitVec.toInt = e.clock.time from time.now] at eq
  rw [show now.toBitVec.toInt = e.clock.time from time.now] at val
  have room : index f+88 ≤ 283 := by unfold index;omega
  rw [route fund size count]
  by_cases before : e.clock.time ≤ RiskWire.signed a.data 205 8
  · obtain ⟨t,op,b⟩ := onTime fund size snap sz sep room now
    obtain ⟨post,last,done⟩ := recorded b above room now
    refine ⟨post,?_,?_⟩
    · change store _ _ now limit _ _ = _
      rw [store,ite_eq_left (eq.mpr before)]
      exact (bind_ok_iff ..).mpr ⟨(),t,op,last⟩
    · rw [time.slot,boundary,val] at done
      simp only [Observation.retain,before,ite_true]
      exact done
  · have b : Block 283 s s fp f.data := ⟨size,fund,fun _ _ => rfl,rfl⟩
    obtain ⟨post,last,done⟩ := recorded b above room now
    refine ⟨post,?_,?_⟩
    · change store _ _ now limit _ _ = _
      rw [store,ite_eq_right (mt eq.mp before)]
      exact last
    · rw [time.slot,val] at done
      simp only [Observation.retain,before,ite_false]
      exact done

end Program.ObserveSaveMark
