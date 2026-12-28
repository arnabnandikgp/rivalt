import FundContext

namespace Program.FundReportInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundingWire FundContext

structure Inputs (s : SvmState) (m st a f x i clk : Ptr)
    (market state risk fund acc : Raw) (ix : Bytes) (c : RiskWire.Clock) : Prop where
  data : Images s a f x risk fund acc
  terms : BytesAt s m market.data
  status : BytesAt s st state.data
  instruction : BytesAt s i ix
  marketSize : market.data.length = 83
  stateSize : state.data.length = 51
  size : ix.length = 168
  count : Wire.read fund.data 63 4 ≤ 32
  clock : ObserveTime.Values s clk c
  positive : 0 ≤ c.time

def key32 (xs : Bytes) (i : Nat) : Key := BitVec.ofNat 256 (Wire.read xs i 32)

theorem recover (xs : Bytes) (i : Nat) : (key32 xs i).toNat = Wire.read xs i 32 := by
  rw [key32,BitVec.toNat_ofNat,Nat.mod_eq_of_lt (show Wire.read xs i 32 < 2^256 from
    OwnerDelegate.readBound xs i 32)]

theorem source {s : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (i : Nat) (fit : i+32 ≤ xs.length) : AccountImage.KeyAt s (p+UInt64.ofNat i) (key32 xs i) := by
  have size : ((xs.drop i).take 32).length = 32 := by
    simp only [List.length_take,List.length_drop];omega
  have eq := (Output.recover ((xs.drop i).take 32)).2
  rw [size] at eq
  rw [AccountImage.KeyAt,recover,Wire.read,eq]
  apply Output.slice im
  intro j _
  rw [UInt64.add_assoc,← UInt64.ofNat_add]

theorem same {s : SvmState} {p q : Ptr} {v w : Key}
    (a : AccountImage.KeyAt s p v) (b : AccountImage.KeyAt s q w) :
    pubkeyEq p q s = .ok (v == w) s := by
  apply (pubkeyEq_ok_iff ..).mpr
  refine ⟨?_,rfl⟩
  apply Bool.eq_iff_iff.mpr
  rw [beq_iff_eq,decide_eq_true_eq,AccountImage.keyEq a b]

theorem nonzero {s : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (i : Nat) (fit : i+32 ≤ xs.length) :
    Create.nonzero (p+UInt64.ofNat i) s = .ok (decide (Wire.read xs i 32 ≠ 0)) s := by
  have zero : key32 xs i = 0 ↔ Wire.read xs i 32 = 0 := by
    rw [← BitVec.toNat_inj,recover];rfl
  rw [CreateSignStore.nonzero (source im i fit)]
  simp only [Ne,zero]

def metadata (m st a f i seq : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 a 169) == (← loadU64 st 42) && seq > 0 &&
    (← pubkeyEq (a+79) (m+47))) 6018
  SolanaM.require ((← pubkeyEq (i+48) (a+79)) && (← loadU64 i 40) == seq &&
    (← loadU64 i 80) == (← loadU64 f 55) && (← loadU64 i 88) == (← loadU64 f 43) &&
    (← Create.nonzero (i+136))) 6029

def Current (market state risk : Raw) :=
  word risk 169 = word state 42 ∧ key risk 79 = key market 47 ∧ 0 < word risk 111

def Metadata (risk fund : Raw) (ix : Bytes) :=
  Wire.read ix 40 8 = Wire.read risk.data 111 8 ∧ Wire.read ix 48 32 = Wire.read risk.data 79 32 ∧
  Wire.read ix 80 8 = Wire.read fund.data 55 8 ∧ Wire.read ix 88 8 = Wire.read fund.data 43 8 ∧
  Wire.read ix 136 32 ≠ 0

variable {s : SvmState} {m st a f x i clk : Ptr} {market state risk fund acc : Raw}
    {ix : Bytes} {c : RiskWire.Clock}

theorem checked (h : Inputs s m st a f x i clk market state risk fund acc ix c) (t : SvmState) :
    metadata m st a f i (s.readU64 (a+111)) s = .ok () t ↔
      (Current market state risk ∧ Metadata risk fund ix) ∧ t = s := by
  have r := h.data.risk
  have g := h.data.fund
  have nr := h.data.riskSize
  have ng := h.data.fundSize
  have ni := h.size
  have ns := h.stateSize
  have nm := h.marketSize
  have rev : s.readU64 (a+169) = word risk 169 := OwnerRead.wordAt r 169 (by omega)
  have status : s.readU64 (st+42) = word state 42 := OwnerRead.wordAt h.status 42 (by omega)
  have seq : s.readU64 (a+111) = word risk 111 := OwnerRead.wordAt r 111 (by omega)
  have feed : AccountImage.KeyAt s (a+79) (key risk 79) := AccountImage.asKey r 79 (by omega)
  have off : pubkeyEq (a+79) (m+47) s = .ok (key risk 79 == key market 47) s :=
    same feed (AccountImage.asKey h.terms 47 (by omega))
  have oracle : pubkeyEq (i+48) (a+79) s = .ok (key32 ix 48 == key32 risk.data 79) s :=
    same (source h.instruction 48 (by omega)) feed
  have digest : Create.nonzero (i+136) s = .ok (decide (Wire.read ix 136 32 ≠ 0)) s :=
    nonzero h.instruction 136 (by omega)
  have eq : key32 ix 48 = key32 risk.data 79 ↔ Wire.read ix 48 32 = Wire.read risk.data 79 32 := by
    rw [← BitVec.toNat_inj,recover,recover]
  have id : (s.readU64 (i+40)).toNat = Wire.read ix 40 8 := read64 h.instruction 40 (by omega)
  have revision : (s.readU64 (i+80)).toNat = Wire.read ix 80 8 := read64 h.instruction 80 (by omega)
  have target : (s.readU64 (i+88)).toNat = Wire.read ix 88 8 := read64 h.instruction 88 (by omega)
  have u : (s.readU64 (f+55)).toNat = Wire.read fund.data 55 8 := read64 g 55 (by omega)
  have v : (s.readU64 (f+43)).toNat = Wire.read fund.data 43 8 := read64 g 43 (by omega)
  have n : (s.readU64 (a+111)).toNat = Wire.read risk.data 111 8 := read64 r 111 (by omega)
  let b := (s.readU64 (a+169) == s.readU64 (st+42) && s.readU64 (a+111) > 0 &&
    (key risk 79 == key market 47))
  have first : b = true ↔ Current market state risk := by
    simp [b,Current,rev,status,seq];grind
  simp only [metadata,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,off]
  by_cases ready : b = true
  · have pass : SolanaM.require b 6018 s = .ok () s := (require_ok_iff ..).mpr ⟨ready,rfl⟩
    unfold b at pass
    simp only [pass,oracle,digest,first.mp ready,true_and]
    rw [require_ok_iff]
    simp only [Bool.and_eq_true,beq_iff_eq,eq,decide_eq_true_eq,← UInt64.toNat_inj,id,revision,target,u,v,n,
      Metadata]
    grind
  · have fail : SolanaM.require b 6018 s = .err 6018 s := by
      simp only [SolanaM.require,ite_eq_right ready,SolanaM.fail]
    unfold b at fail
    simp only [fail,mt first.mpr ready,false_and]
    simp

end Program.FundReportInput
