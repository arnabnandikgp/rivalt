import FundSampleFinish

namespace Program.FundSampleSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer

def buf (s : SvmState) := s.stackSp-80
def alloc (s : SvmState) := {s with stackSp := buf s}
def base (s : SvmState) := FundPremium.scratch (alloc s)

structure Frame (s t : SvmState) : Prop where
  above : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → t.mem j = s.mem j
  level : t.stackSp.toNat ≤ s.stackSp.toNat
  quiet : traceOf t = traceOf s

structure Input (s : SvmState) (r m a f x i clk : Ptr)
    (rep terms risk fund prev : Raw) (ix : Bytes) (c : RiskWire.Clock) : Prop where
  data : Data s r m a f x i rep terms risk fund prev ix
  pointers : Pointers r m a f x i (buf s)
  clock : ObserveTime.Values s clk c
  top : s.stackSp.toNat ≤ clk.toNat
  size : clk.toNat+40 ≤ 2^64
  room : 536 ≤ s.stackSp.toNat
  positive : 0 ≤ c.time
  ready : FundContext.Ready risk fund prev

variable {s t u : SvmState} {r m a f x i q clk : Ptr} {rep terms risk fund prev z : Raw}
    {ix log : Bytes} {c : RiskWire.Clock}

theorem Frame.source (h : Frame s t) (d : Source s q ix) : Source t q ix := by
  refine ⟨⟨d.image.fits,?_⟩,Nat.le_trans h.level d.above⟩
  intro j hj
  have lim := d.image.fits
  have pos := d.above
  rw [h.above _ (by rw [u64_add_ofNat_toNat_noWrap (by omega)];omega),d.image.data]

theorem Frame.data (h : Frame s t) (d : Data s r m a f x i rep terms risk fund prev ix) :
    Data t r m a f x i rep terms risk fund prev ix :=
  ⟨h.source d.reporter,h.source d.market,h.source d.riskImage,h.source d.fundImage,h.source d.acc,
    h.source d.instruction,d.lenM,d.lenA,d.lenF,d.lenX,d.lenI⟩

theorem Frame.next (h : Frame s t) (g : Frame t u) : Frame s u :=
  ⟨fun _ k => (g.above _ (Nat.le_trans h.level k)).trans (h.above _ k),
    Nat.le_trans g.level h.level,g.quiet.trans h.quiet⟩

theorem Frame.finish (h : Frame s t) (g : Effect t u x z log) : Effect s u x z log :=
  ⟨g.data,g.size,fun _ k no => (g.keep _ (Nat.le_trans h.level k) no).trans (h.above _ k),
    g.trace.trans (OwnerEmit.loggedTrace _ h.quiet)⟩

variable (h : Input s r m a f x i clk rep terms risk fund prev ix c)

include h in
theorem Input.space : (buf s).toNat+80 = s.stackSp.toNat ∧ (base s).toNat+96 = (buf s).toNat := by
  have room := h.room
  have eq : (buf s).toNat+80 = s.stackSp.toNat := by
    rw [buf,u64_sub_toNat_noWrap (by change 80 ≤ _;omega),show (80:Ptr).toNat = 80 by rfl]
    omega
  refine ⟨eq,?_⟩
  change (buf s-96).toNat+96 = _
  rw [u64_sub_toNat_noWrap (by change 96 ≤ _;omega),show (96:Ptr).toNat = 96 by rfl]
  omega

include h in
theorem Input.region : FundPremium.Layout (alloc s) (buf s) i := by
  have top := h.data.instruction.above
  have room := h.room
  have lo := h.space.1
  exact ⟨by change 96 ≤ (buf s).toNat;omega,Nat.le_refl _,by omega⟩

include h in
theorem Input.read : FundFields.Read (alloc s) a f i risk fund ix :=
  ⟨⟨h.data.riskImage.image.fits,h.data.riskImage.image.data⟩,
    ⟨h.data.fundImage.image.fits,h.data.fundImage.image.data⟩,
    ⟨h.data.instruction.image.fits,h.data.instruction.image.data⟩,h.data.lenA,h.data.lenF,
    h.data.lenI⟩

include h in
theorem Input.images (f0 : Frame s t) : FundContext.Images t a f x risk fund prev :=
  ⟨(f0.source h.data.riskImage).image,(f0.source h.data.fundImage).image,(f0.source h.data.acc).image,
    h.data.lenA,h.data.lenF,h.data.lenX⟩

end Program.FundSampleSpace
